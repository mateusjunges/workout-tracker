import test from 'node:test'
import assert from 'node:assert/strict'
import { releaseNotes, submit, waitForBuild } from './app-review.mjs'

const notes = { 'en-US': 'Change the weight.\nTap the bar.', 'pt-BR': 'Ajuste a carga.' }
const release = {
  tag_name: 'v1.6.0',
  body: "Intro\r\n## en-US\r\nChange the weight.\r\nTap the bar.\r\n\r\n## pt-BR\r\nAjuste a carga.\r\n## What's Changed\r\nPR links",
}

test('only the two localized sections go to Apple', () => {
  assert.deepEqual(releaseNotes(release, '1.6.0'), notes)
})

test('rejects missing, empty, oversized or duplicate notes and unexpected releases', () => {
  for (const changes of [
    { body: null }, { body: '## en-US\nNew\n## pt-BR\n' },
    { body: release.body + '\n## pt-BR\nMore' }, { body: release.body.replace('Ajuste', 'x'.repeat(4001)) },
    { draft: true }, { prerelease: true }, { tag_name: 'v1.6.1' },
  ]) assert.throws(() => releaseNotes({ ...release, ...changes }, '1.6.0'))
})

function builds(processingState = 'VALID', expired = false) {
  return {
    data: [{
      id: 'uploaded', attributes: { processingState, expired, version: '16' },
      relationships: { preReleaseVersion: { data: { id: 'train' } } },
    }],
    included: [{ type: 'preReleaseVersions', id: 'train', attributes: { platform: 'IOS', version: '1.6.0' } }],
  }
}

test('waits through missing and processing builds and ignores wrong versions, platforms and build numbers', async () => {
  const wrongVersion = builds(), wrongPlatform = builds(), wrongNumber = builds()
  wrongVersion.included[0].attributes.version = '1.5.0'
  wrongPlatform.included[0].attributes.platform = 'MAC_OS'
  wrongNumber.data[0].attributes.version = '17'
  const queue = [{ data: [] }, wrongVersion, wrongPlatform, wrongNumber, builds('PROCESSING'), builds()]
  const id = await waitForBuild(() => queue.shift(), 'app', '1.6.0', '16', () => {})
  assert.equal(id, 'uploaded')
  assert.equal(queue.length, 0)
})

test('stops on failed, invalid or expired builds', async () => {
  for (const result of [builds('FAILED'), builds('INVALID'), builds('VALID', true)]) {
    await assert.rejects(waitForBuild(() => result, 'app', '1.6.0', '16'), /FAILED|INVALID|expired/)
  }
})

function store({ state, active, items = [], linked = 'uploaded' } = {}) {
  const writes = []
  const versions = [{ attributes: { appStoreState: 'READY_FOR_SALE', versionString: '1.5.0' } }]
  if (state) versions.unshift({ id: 'version', attributes: {
    versionString: '1.6.0', releaseType: 'AFTER_APPROVAL', appStoreState: state,
  } })
  const review = { id: 'review', attributes: { state: active } }
  const api = async (path, method = 'GET', data) => {
    if (method !== 'GET') writes.push({ path, method, data })
    switch (path.split('?')[0]) {
      case 'apps': return { data: [{ id: 'app', attributes: { bundleId: 'dev.junges.WorkoutTracker' } }] }
      case 'builds': return builds()
      case 'apps/app/appStoreVersions': return { data: versions }
      case 'appStoreVersions': return { data: { id: 'version' } }
      case 'appStoreVersions/version/build': return { data: { id: linked } }
      case 'appStoreVersions/version/appStoreVersionLocalizations':
        return { data: Object.keys(notes).map(locale => ({ id: locale, attributes: { locale } })) }
      case 'appStoreVersions/version/appStoreReviewDetail':
        return { data: { id: 'detail', attributes: { notes: 'Version 1.5.0 old notes\n\nSetup instructions' } } }
      case 'apps/app/reviewSubmissions': return { data: active ? [review] : [] }
      case 'reviewSubmissions': return { data: review }
      case 'reviewSubmissionItems': items.push(data.relationships.appStoreVersion.data.id); return {}
      case 'reviewSubmissions/review/items':
        return { data: items.map(id => ({ relationships: { appStoreVersion: { data: { id } } } })) }
      case 'reviewSubmissions/review':
        return { data: { attributes: { state: 'WAITING_FOR_REVIEW', submittedDate: '2026-12-26' } } }
      default:
        if (method === 'PATCH' && /^appStore(ReviewDetails|VersionLocalizations)\//.test(path)) return {}
        assert.fail(`Unexpected ${method} ${path}`)
    }
  }
  return { run: () => submit(api, '1.6.0', '16', notes), writes }
}

test('submits just the uploaded build with automatic release, both notes and standing instructions', async () => {
  const { run, writes } = store()
  await run()
  const created = writes[0].data
  assert.equal(created.relationships.build.data.id, 'uploaded')
  assert.equal(created.attributes.versionString, '1.6.0')
  assert.equal(created.attributes.releaseType, 'AFTER_APPROVAL')
  for (const [locale, text] of Object.entries(notes)) {
    assert.equal(writes.find(w => w.data.id === locale).data.attributes.whatsNew, text)
  }
  assert.equal(writes.find(w => w.data.id === 'detail').data.attributes.notes,
    'Version 1.6.0 — Change the weight. Tap the bar.\n\nSetup instructions')
  assert.equal(writes.at(-1).data.attributes.submitted, true)
})

test('retry resumes an empty or populated matching review without duplicate items', async () => {
  for (const existing of [false, true]) {
    const { run, writes } = store({ state: 'PREPARE_FOR_SUBMISSION', active: 'READY_FOR_REVIEW',
      items: existing ? ['version'] : [] })
    await run()
    assert.deepEqual(writes.filter(w => w.method === 'POST').map(w => w.path),
      existing ? [] : ['reviewSubmissionItems'])
    assert.equal(writes.at(-1).data.attributes.submitted, true)
  }
})

test('already submitted version makes no writes', async () => {
  const { run, writes } = store({ state: 'WAITING_FOR_REVIEW' })
  await run()
  assert.deepEqual(writes, [])
})

test('conflicts stop before modifying the listing or another submission', async () => {
  const state = 'PREPARE_FOR_SUBMISSION'
  for (const scenario of [
    { state, linked: 'other' }, { active: 'IN_REVIEW' }, { state: 'REJECTED' },
    { state, active: 'READY_FOR_REVIEW', items: ['other'] },
    { state, active: 'READY_FOR_REVIEW', items: ['version', 'other'] },
  ]) {
    const { run, writes } = store(scenario)
    await assert.rejects(run())
    assert.deepEqual(writes, [])
  }
})

test('rechecks the selected build immediately before sending the submission', async () => {
  const { run, writes } = store({ linked: 'replacement' })
  await assert.rejects(run(), /changed before submission/)
  assert.ok(!writes.some(w => w.data.attributes?.submitted))
})

test('processing timeout allows a later retry without a new upload', async t => {
  t.mock.timers.enable({ apis: ['Date'], now: 0 })
  const advance = () => t.mock.timers.tick(56 * 60_000)
  await assert.rejects(waitForBuild(() => builds('PROCESSING'), 'app', '1.6.0', '16', advance), /still unavailable/)
})
