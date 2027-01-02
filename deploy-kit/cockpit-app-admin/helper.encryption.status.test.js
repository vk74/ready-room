/* Version: 0.29.25
 * Purpose: Table tests for encryption-status normalization, alert banners, and rotation action descriptors.
 * File: helper.encryption.status.test.js
 *
 * Changes in v0.29.25:
 * - Covers expires_at, operations_count, max_operations, and the dek_expired warning.
 *
 * Changes in v0.29.22:
 * - Fixtures use plaintext_counts.pulse_private_key.
 *
 * Changes in v0.29.21:
 * - Covers normalizeEncryptionStatus, deriveEncryptionAlerts, and encryptionRotateActions.
 */

'use strict';

const { test } = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');
const {
  normalizeEncryptionStatus,
  deriveEncryptionAlerts,
  encryptionRotateActions
} = require('./helper.encryption.status.js');

function status(overrides) {
  return Object.assign({
    status: 'ok',
    kek_present: true,
    previous_kek_present: false,
    kek_fingerprint: 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',
    kek_fingerprint_prefix: 'aaaaaaaa',
    kek_match: true,
    missing_secret: false,
    secret_name: 'encryption_key',
    active_key_id: 1,
    staged_key_id: null,
    retired_count: 0,
    plaintext_counts: {
      app_settings: 0,
      webhook_secrets: 0,
      pulse_private_key: 0
    }
  }, overrides || {});
}

test('normalizeEncryptionStatus fills defaults and prefix from fingerprint', function () {
  var snap = normalizeEncryptionStatus({
    kek_fingerprint: 'bbbbbbbbcccccccccccccccccccccccccccccccccccccccccccccccccccccccc',
    active_key_id: '2',
    retired_count: '3',
    plaintext_counts: { app_settings: '1' }
  });
  assert.equal(snap.kek_fingerprint_prefix, 'bbbbbbbb');
  assert.equal(snap.active_key_id, 2);
  assert.equal(snap.retired_count, 3);
  assert.equal(snap.plaintext_counts.app_settings, 1);
  assert.equal(snap.plaintext_total, 1);
  assert.equal(snap.kek_match, true);
  assert.equal(snap.missing_secret, false);
});

test('deriveEncryptionAlerts is ok for a healthy snapshot', function () {
  var alerts = deriveEncryptionAlerts(normalizeEncryptionStatus(status()));
  assert.equal(alerts.level, 'ok');
  assert.equal(alerts.alerts.length, 0);
});

test('deriveEncryptionAlerts warns when previous_kek_present', function () {
  var alerts = deriveEncryptionAlerts(normalizeEncryptionStatus(status({ previous_kek_present: true })));
  assert.equal(alerts.level, 'warning');
  assert.equal(alerts.alerts[0].code, 'previous_kek_present');
});

test('deriveEncryptionAlerts is error when kek_match is false', function () {
  var alerts = deriveEncryptionAlerts(normalizeEncryptionStatus(status({ kek_match: false })));
  assert.equal(alerts.level, 'error');
  assert.equal(alerts.alerts[0].code, 'kek_mismatch');
});

test('deriveEncryptionAlerts is error when missing_secret', function () {
  var alerts = deriveEncryptionAlerts(normalizeEncryptionStatus(status({ missing_secret: true })));
  assert.equal(alerts.level, 'error');
  assert.equal(alerts.alerts[0].code, 'missing_secret');
});

test('deriveEncryptionAlerts warns when plaintext_counts are greater than zero', function () {
  var alerts = deriveEncryptionAlerts(normalizeEncryptionStatus(status({
    plaintext_counts: { app_settings: 1, webhook_secrets: 0, pulse_private_key: 0 }
  })));
  assert.equal(alerts.level, 'warning');
  assert.equal(alerts.alerts[0].code, 'plaintext_counts');
});

test('normalizeEncryptionStatus keeps the rekey policy fields', function () {
  var snap = normalizeEncryptionStatus(status({
    expires_at: '2027-04-02T03:19:00Z',
    operations_count: 42,
    max_operations: 1000000
  }));
  assert.equal(snap.expires_at, '2027-04-02T03:19:00Z');
  assert.equal(snap.operations_count, 42);
  assert.equal(snap.max_operations, 1000000);
  assert.deepEqual(normalizeEncryptionStatus(snap), snap);
});

test('normalizeEncryptionStatus defaults absent or invalid rekey policy fields', function () {
  var cases = [
    status(),
    status({ expires_at: null, operations_count: null, max_operations: null }),
    status({ expires_at: '', operations_count: -5, max_operations: 0 }),
    status({ expires_at: 12345, operations_count: 'many', max_operations: -1 }),
    status({ max_operations: 1.5 }),
    status({ max_operations: true })
  ];
  cases.forEach(function (raw) {
    var snap = normalizeEncryptionStatus(raw);
    assert.equal(snap.expires_at, null);
    assert.equal(snap.operations_count, 0);
    assert.equal(snap.max_operations, null);
  });
});

test('deriveEncryptionAlerts warns when the active data key has expired', function (t) {
  var now = Date.parse('2027-04-02T03:19:00Z');
  t.mock.method(Date, 'now', function () { return now; });

  ['2027-04-01T00:00:00Z', '2027-04-02T03:19:00Z'].forEach(function (expiresAt) {
    var alerts = deriveEncryptionAlerts(normalizeEncryptionStatus(status({ expires_at: expiresAt })));
    assert.equal(alerts.level, 'warning');
    assert.equal(alerts.alerts.length, 1);
    assert.equal(alerts.alerts[0].level, 'warning');
    assert.equal(alerts.alerts[0].code, 'dek_expired');
  });

  ['2027-04-02T03:19:01Z', 'not-a-date', null, undefined].forEach(function (expiresAt) {
    var alerts = deriveEncryptionAlerts(normalizeEncryptionStatus(status({ expires_at: expiresAt })));
    assert.equal(alerts.level, 'ok');
    assert.equal(alerts.alerts.length, 0);
  });
});

test('encryptionRotateActions disables rotation when the snapshot is blocked', function () {
  var healthy = encryptionRotateActions(normalizeEncryptionStatus(status()));
  assert.equal(healthy.kek.label, 'Rotate Master Key (KEK)');
  assert.equal(healthy.dek.label, 'Rotate Data Key (DEK)');
  assert.equal(healthy.all.label, 'Rotate Both (Incident Response)');
  assert.equal(healthy.kek.enabled, true);

  var blocked = encryptionRotateActions(normalizeEncryptionStatus(status({ missing_secret: true })));
  assert.equal(blocked.kek.enabled, false);
  assert.equal(blocked.dek.enabled, false);
  assert.equal(blocked.all.enabled, false);
});

test('helper.encryption.status.js loads as a classic browser script', function () {
  var code = fs.readFileSync(path.join(__dirname, 'helper.encryption.status.js'), 'utf8');
  var sandbox = { window: {} };
  vm.runInNewContext(code, sandbox);
  assert.equal(typeof sandbox.window.normalizeEncryptionStatus, 'function');
  assert.equal(typeof sandbox.window.deriveEncryptionAlerts, 'function');
  assert.equal(typeof sandbox.window.encryptionRotateActions, 'function');
});
