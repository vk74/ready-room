/* Version: 0.29.25
 * Purpose: Pure encryption-status helpers for the Cockpit Password Management panel.
 * Normalizes the rotate-encryption-key.sh --status JSON, derives warning and
 * blocker banners, and describes the three rotation actions. No host calls.
 * Classic browser script; Node tests read it through module.exports.
 * File: helper.encryption.status.js
 *
 * Changes in v0.29.25:
 * - normalizeEncryptionStatus keeps expires_at, operations_count, and max_operations of the active data key.
 * - deriveEncryptionAlerts warns with dek_expired when expires_at has passed.
 *
 * Changes in v0.29.22:
 * - plaintextTotal and normalizeEncryptionStatus read plaintext_counts.pulse_private_key.
 *
 * Changes in v0.29.21:
 * - normalizeEncryptionStatus maps key ids, fingerprint prefix, secret presence, and plaintext counts.
 * - deriveEncryptionAlerts warns when a previous KEK is present or plaintext secrets remain, and reports a blocker when the fingerprint does not match or the Podman secret is missing.
 * - encryptionRotateActions describes Rotate Master Key (KEK), Rotate Data Key (DEK), and Rotate Both (Incident Response).
 */

function asString(value) {
  return typeof value === 'string' ? value : '';
}

function asBool(value) {
  return value === true;
}

function asCount(value) {
  var n = Number(value);
  if (!isFinite(n) || n < 0) return 0;
  return Math.floor(n);
}

function asKeyId(value) {
  if (value === null || value === undefined || value === '') return null;
  var n = Number(value);
  if (!isFinite(n) || n <= 0) return null;
  return Math.floor(n);
}

/* asPositiveInt returns a positive integer, or null for anything else. */
function asPositiveInt(value) {
  if (typeof value !== 'number' && (typeof value !== 'string' || value.trim() === '')) return null;
  var n = Number(value);
  if (!isFinite(n) || n <= 0 || Math.floor(n) !== n) return null;
  return n;
}

function plaintextTotal(counts) {
  var src = counts && typeof counts === 'object' ? counts : {};
  return asCount(src.app_settings) + asCount(src.webhook_secrets) + asCount(src.pulse_private_key);
}

/* normalizeEncryptionStatus maps a raw --status payload onto a stable object. */
function normalizeEncryptionStatus(raw) {
  var src = raw && typeof raw === 'object' ? raw : {};
  var counts = src.plaintext_counts && typeof src.plaintext_counts === 'object' ? src.plaintext_counts : {};
  var prefix = asString(src.kek_fingerprint_prefix);
  if (!prefix && asString(src.kek_fingerprint).length >= 8) {
    prefix = asString(src.kek_fingerprint).slice(0, 8);
  }
  return {
    status: asString(src.status) || 'error',
    kek_present: asBool(src.kek_present),
    previous_kek_present: asBool(src.previous_kek_present),
    kek_fingerprint: asString(src.kek_fingerprint),
    kek_fingerprint_prefix: prefix,
    kek_match: src.kek_match !== false,
    missing_secret: asBool(src.missing_secret),
    secret_name: asString(src.secret_name) || 'encryption_key',
    active_key_id: asKeyId(src.active_key_id),
    staged_key_id: asKeyId(src.staged_key_id),
    retired_count: asCount(src.retired_count),
    expires_at: asString(src.expires_at) || null,
    operations_count: asCount(src.operations_count),
    max_operations: asPositiveInt(src.max_operations),
    plaintext_counts: {
      app_settings: asCount(counts.app_settings),
      webhook_secrets: asCount(counts.webhook_secrets),
      pulse_private_key: asCount(counts.pulse_private_key)
    },
    plaintext_total: plaintextTotal(counts)
  };
}

/* deriveEncryptionAlerts returns blocker and warning banners for the encryption card. */
function deriveEncryptionAlerts(status) {
  var snap = normalizeEncryptionStatus(status);
  var alerts = [];
  if (snap.missing_secret) {
    alerts.push({
      level: 'error',
      code: 'missing_secret',
      message: 'Podman secret for the master encryption key is missing.'
    });
  }
  if (!snap.kek_match) {
    alerts.push({
      level: 'error',
      code: 'kek_mismatch',
      message: 'Master key fingerprint does not match the wrapped data keys in the database.'
    });
  }
  if (snap.previous_kek_present) {
    alerts.push({
      level: 'warning',
      code: 'previous_kek_present',
      message: 'A previous master key is still stored. Finish or roll back the in-progress KEK rotation.'
    });
  }
  if (snap.plaintext_total > 0) {
    alerts.push({
      level: 'warning',
      code: 'plaintext_counts',
      message: 'Some confidential values are still stored in plaintext (' + snap.plaintext_total + ').'
    });
  }
  if (snap.expires_at !== null && Date.parse(snap.expires_at) <= Date.now()) {
    alerts.push({
      level: 'warning',
      code: 'dek_expired',
      message: 'The active data key has expired. The daily automatic rotation will replace it, or you can rotate it now.'
    });
  }
  var level = 'ok';
  var i;
  for (i = 0; i < alerts.length; i++) {
    if (alerts[i].level === 'error') {
      level = 'error';
      break;
    }
    if (alerts[i].level === 'warning') level = 'warning';
  }
  return { level: level, alerts: alerts };
}

/* encryptionRotateActions describes the three rotation buttons and their confirm text. */
function encryptionRotateActions(status) {
  var snap = normalizeEncryptionStatus(status);
  var blocked = snap.missing_secret === true || snap.kek_match === false;
  return {
    kek: {
      id: 'kek',
      mode: 'kek',
      label: 'Rotate Master Key (KEK)',
      confirmTitle: 'Rotate Master Key (KEK)',
      confirmLead: 'This generates a new master key, rewraps the data keys, and restarts backend and worker. Keep an offline copy of the current key before continuing.',
      enabled: !blocked
    },
    dek: {
      id: 'dek',
      mode: 'dek',
      label: 'Rotate Data Key (DEK)',
      confirmTitle: 'Rotate Data Key (DEK)',
      confirmLead: 'This stages a new data key, re-encrypts confidential values, and restarts backend and worker.',
      enabled: !blocked
    },
    all: {
      id: 'all',
      mode: 'all',
      label: 'Rotate Both (Incident Response)',
      confirmTitle: 'Rotate Both (Incident Response)',
      confirmLead: 'This rotates the master key and then the data key. Afterward, rotate the SMTP password, bot webhook signing secrets, and take a fresh encrypted backup.',
      enabled: !blocked
    }
  };
}

if (typeof window !== 'undefined') {
  window.normalizeEncryptionStatus = normalizeEncryptionStatus;
  window.deriveEncryptionAlerts = deriveEncryptionAlerts;
  window.encryptionRotateActions = encryptionRotateActions;
}

if (typeof module !== 'undefined' && module.exports) {
  module.exports = {
    normalizeEncryptionStatus: normalizeEncryptionStatus,
    deriveEncryptionAlerts: deriveEncryptionAlerts,
    encryptionRotateActions: encryptionRotateActions
  };
}
