import { test } from 'node:test';
import assert from 'node:assert/strict';
import { candidateApps, destinationFolder, replacementPlan, BUNDLE_ID, APP_NAME } from '../lib/install.mjs';

test('installs into /Applications when it is writable', () => {
  assert.equal(destinationFolder({ isWritable: () => true, home: '/Users/a' }), '/Applications');
});

test('falls back to ~/Applications when /Applications is not writable', () => {
  assert.equal(destinationFolder({ isWritable: () => false, home: '/Users/a' }), '/Users/a/Applications');
});

test('looks for an installed copy in both places, system first', () => {
  assert.deepEqual(candidateApps('/Users/a'), [`/Applications/${APP_NAME}`, `/Users/a/Applications/${APP_NAME}`]);
});

test('replaces only its own app and refuses to overwrite anything else', () => {
  assert.equal(replacementPlan({ exists: false, bundleId: null }), 'fresh');
  assert.equal(replacementPlan({ exists: true, bundleId: BUNDLE_ID }), 'replace');
  assert.equal(replacementPlan({ exists: true, bundleId: 'com.example.other' }), 'refuse');
  assert.equal(replacementPlan({ exists: true, bundleId: null }), 'refuse');
});
