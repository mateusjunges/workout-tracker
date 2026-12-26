import { sign } from 'node:crypto'
import { readFileSync } from 'node:fs'
import { setTimeout as sleep } from 'node:timers/promises'

const bundleId = 'dev.junges.WorkoutTracker'
const locales = ['en-US', 'pt-BR']

export function releaseNotes(release, version) {
  if (release.draft || release.prerelease || !version ||
      ![version, 'v' + version].includes(release.tag_name)) {
    throw new Error('Expected a published, stable release for the uploaded version')
  }

  const notes = {}
  const sections = (release.body ?? '').replaceAll('\r\n', '\n').split(/^#{1,2}[ \t]+/m).slice(1)
  for (const section of sections) {
    const [heading, ...lines] = section.split('\n')
    const locale = heading.trim()
    if (!locales.includes(locale)) continue
    if (locale in notes) throw new Error(`Duplicate release heading ## ${locale}`)
    notes[locale] = lines.join('\n').trim()
  }
  for (const locale of locales) {
    if (!notes[locale] || notes[locale].length > 4000) {
      throw new Error(`Add 1–4000 characters under ## ${locale} in the GitHub release, then rerun this job`)
    }
  }
  return notes
}

// Sign each request because Apple can take longer to process a build than a token lasts.
function token({ KEY_ID, ISSUER_ID, KEY }) {
  if (!KEY_ID || !ISSUER_ID || !KEY) throw new Error('Missing App Store Connect credentials')
  const encode = value => Buffer.from(JSON.stringify(value)).toString('base64url')
  const now = Math.floor(Date.now() / 1000)
  const header = encode({ alg: 'ES256', kid: KEY_ID, typ: 'JWT' })
  const claims = encode({ iss: ISSUER_ID, iat: now - 10, exp: now + 600, aud: 'appstoreconnect-v1' })
  const message = `${header}.${claims}`
  const signature = sign('sha256', Buffer.from(message), { key: KEY, dsaEncoding: 'ieee-p1363' })
  return `${message}.${signature.toString('base64url')}`
}

export async function request(path, method = 'GET', data) {
  const response = await fetch('https://api.appstoreconnect.apple.com/v1/' + path, {
    method, redirect: 'error', signal: AbortSignal.timeout(60_000),
    headers: { Authorization: 'Bearer ' + token(process.env), 'Content-Type': 'application/json' },
    body: data && JSON.stringify({ data }),
  })
  const result = response.status === 204 ? {} : await response.json()
  if (!response.ok) {
    const reason = result.errors?.map(e => e.detail || e.title).join(' / ')
    throw new Error(`${method} ${path} returned ${response.status}: ${reason}`)
  }
  if (result.links?.next) throw new Error(`Unexpected extra results for ${path}`)
  return result
}

export async function waitForBuild(api, app, version, build, pause = sleep) {
  const path = `builds?filter[app]=${app}&filter[version]=${build}&include=preReleaseVersion`
  const deadline = Date.now() + 55 * 60_000
  do {
    const { data, included = [] } = await api(path)
    const train = included.find(v => v.type === 'preReleaseVersions' &&
      v.attributes.platform === 'IOS' && v.attributes.version === version)
    const matches = data.filter(b => train && b.attributes.version === build &&
      b.relationships.preReleaseVersion.data?.id === train.id)
    if (matches.length > 1) throw new Error('Multiple matching iOS builds')
    const match = matches[0]
    if (match) {
      const { processingState, expired } = match.attributes
      if (expired || !['VALID', 'PROCESSING'].includes(processingState)) {
        throw new Error(`Build ${version} (${build}) is ${expired ? 'expired' : processingState}`)
      }
      if (processingState === 'VALID') return match.id
    }
    console.log(`Waiting for Apple to process iOS ${version} (${build})`)
    await pause(30_000)
  } while (Date.now() < deadline)
  throw new Error('Build still unavailable. Rerun the App Review job once processing finishes.')
}

const relation = (type, id) => ({ data: { type, id } })

async function updateListing(api, versionId, version, notes) {
  const path = 'appStoreVersions/' + versionId
  const { data: listings } = await api(path + '/appStoreVersionLocalizations')
  if (listings.length !== locales.length || !locales.every(l => listings.some(x => x.attributes.locale === l))) {
    throw new Error('Expected en-US and pt-BR listings. Check the languages in App Store Connect.')
  }
  for (const { id, attributes } of listings) {
    const whatsNew = notes[attributes.locale]
    if (attributes.whatsNew === whatsNew) continue
    await api('appStoreVersionLocalizations/' + id, 'PATCH', {
      type: 'appStoreVersionLocalizations', id, attributes: { whatsNew },
    })
  }

  // Keep the standing instructions Apple copies forward, replacing only the
  // introductory "Version x.y.z ..." paragraph with the new English summary.
  const { data: review } = await api(path + '/appStoreReviewDetail')
  const previous = review?.attributes.notes ?? ''
  const instructions = previous.replace(/^Version \d+(?:\.\d+){0,2} [^\n]+\n\n/, '')
  const summary = notes['en-US'].replace(/\s+/g, ' ')
  const updated = `Version ${version} — ${summary}\n\n${instructions}`
  if (review && updated !== previous) {
    await api('appStoreReviewDetails/' + review.id, 'PATCH', {
      type: 'appStoreReviewDetails', id: review.id,
      attributes: { notes: updated.length <= 4000 ? updated : instructions },
    })
  }
}

async function checkItems(api, submissionId, versionId, allowEmpty = false) {
  const { data } = await api(`reviewSubmissions/${submissionId}/items?include=appStoreVersion`)
  if (!data.length && allowEmpty) return false
  if (data.length !== 1 || data[0].relationships.appStoreVersion?.data?.id !== versionId) {
    throw new Error('The review must contain only this iOS version. Check App Store Connect.')
  }
  return true
}

export async function submit(api, version, build, notes) {
  if (!build || !/^\d+$/.test(build)) throw new Error('Missing or invalid TestFlight build number')
  const { data: apps } = await api('apps?filter[bundleId]=' + bundleId)
  if (apps.length !== 1 || apps[0].attributes.bundleId !== bundleId) {
    throw new Error('Expected the Track Your Workouts app')
  }
  const app = apps[0].id
  const buildId = await waitForBuild(api, app, version, build)
  const { data: versions } = await api(`apps/${app}/appStoreVersions?filter[platform]=IOS&limit=200`)
  let target = versions.find(v => v.attributes.versionString === version)
  if (target) {
    const { data: linked } = await api(`appStoreVersions/${target.id}/build`)
    if (linked?.id !== buildId) throw new Error('App Store version has a different build')
    const state = target.attributes.appStoreState
    if (['WAITING_FOR_REVIEW', 'IN_REVIEW', 'PENDING_APPLE_RELEASE', 'READY_FOR_SALE'].includes(state)) {
      console.log(`Already submitted ${version} (${build}): ${state}`)
      return
    }
    if (!['PREPARE_FOR_SUBMISSION', 'READY_FOR_REVIEW'].includes(state) ||
        target.attributes.releaseType !== 'AFTER_APPROVAL') {
      throw new Error(`Check existing version ${version} and its release settings (${state})`)
    }
  }

  // A failed run can leave a draft. Never submit somebody else's review items.
  const states = 'READY_FOR_REVIEW,WAITING_FOR_REVIEW,IN_REVIEW,UNRESOLVED_ISSUES,CANCELING'
  const { data: active } = await api(`apps/${app}/reviewSubmissions?filter[platform]=IOS&filter[state]=${states}`)
  let review = active[0]
  let hasItem = false
  if (review) {
    if (!target || active.length !== 1 || review.attributes.state !== 'READY_FOR_REVIEW') {
      throw new Error('Another iOS review is active. Resolve it before retrying.')
    }
    hasItem = await checkItems(api, review.id, target.id, true)
  }

  if (!target) {
    const live = versions.find(v => v.attributes.appStoreState === 'READY_FOR_SALE')
    if (!live) throw new Error('An existing App Store listing is required')
    const result = await api('appStoreVersions', 'POST', {
      type: 'appStoreVersions',
      attributes: {
        versionString: version, platform: 'IOS', releaseType: 'AFTER_APPROVAL',
        copyright: live.attributes.copyright,
      },
      relationships: { app: relation('apps', app), build: relation('builds', buildId) },
    })
    target = result.data
  }
  await updateListing(api, target.id, version, notes)

  if (!review) {
    const result = await api('reviewSubmissions', 'POST', {
      type: 'reviewSubmissions', attributes: { platform: 'IOS' },
      relationships: { app: relation('apps', app) },
    })
    review = result.data
  }
  if (!hasItem) {
    await api('reviewSubmissionItems', 'POST', {
      type: 'reviewSubmissionItems',
      relationships: {
        reviewSubmission: relation('reviewSubmissions', review.id),
        appStoreVersion: relation('appStoreVersions', target.id),
      },
    })
  }

  await checkItems(api, review.id, target.id)
  const { data: selected } = await api(`appStoreVersions/${target.id}/build`)
  if (selected?.id !== buildId) throw new Error('Selected build changed before submission')
  const { data } = await api('reviewSubmissions/' + review.id, 'PATCH', {
    type: 'reviewSubmissions', id: review.id, attributes: { submitted: true },
  })
  if (!data.attributes.submittedDate) throw new Error('Apple did not confirm submission')
  console.log(`Submitted iOS ${version} (${build}): ${data.attributes.state}`)
}

if (import.meta.main) {
  const { VERSION, BUILD } = process.env
  const release = JSON.parse(readFileSync(process.argv[2], 'utf8'))
  await submit(request, VERSION, BUILD, releaseNotes(release, VERSION))
}
