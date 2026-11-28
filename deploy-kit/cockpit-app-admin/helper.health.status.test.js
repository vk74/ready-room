/* Version: 0.28.12
 * Purpose: Table tests for health-status normalization, privileged security merge,
 * alert banners, and the Passwords & Secrets catalog.
 * File: helper.health.status.test.js
 *
 * Changes in v0.28.12:
 * - A stopped optional pgAdmin is level stopped and does not raise an alert. A failed or unhealthy pgAdmin stays critical.
 * - cpu_percent, disk_usage_bytes, disk_source, and runtime_badge are normalized.
 *
 * Changes in v0.28.11:
 * - Covers container catalogs, level and diagnosis rules, UFW and fail2ban merge, host checks, alert banners, and secret unlock.
 * - Rules summaries and fail2ban logs normalize from string arrays. A live secret account overrides the catalog account.
 */

'use strict';

const { test } = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');
const {
  CONTAINER_HEALTH_CATALOG,
  CREDENTIALS_CATALOG,
  normalizeHealthSnapshot,
  deriveHealthAlerts,
  normalizeSecretsPayload
} = require('./helper.health.status.js');

const QUADLET_DRIFT_DIAGNOSIS = 'Outdated Quadlet HealthCmd quote syntax in running container. All internal probes are reachable — click "Re-render Units & Restart Stack" to fix.';

function container(name, overrides) {
  return Object.assign({
    name: name,
    systemd_state: 'active',
    container_state: 'running',
    status_text: 'Up 2 hours',
    health_status: 'healthy',
    failing_streak: 0,
    last_output: 'ok',
    quadlet_drift: false,
    mem_usage_bytes: 1048576,
    mem_limit_bytes: 10485760,
    mem_percent: 10,
    probes: [{ id: 'ping', label: 'Ping', status: 'ok', detail: 'ok' }]
  }, overrides || {});
}

function healthySecurity() {
  return {
    ufw: {
      privileged_read: true,
      installed: true,
      active: true,
      app_ports_ok: true,
      missing_ports: [],
      admin_access_mode: 'subnet',
      admin_allowed: '10.0.0.0/8',
      admin_rules_ok: true,
      rules_summary: '22, 80, 443, 9090 allowed'
    },
    fail2ban: {
      privileged_read: true,
      installed: true,
      service_active: true,
      kit_jail_present: true,
      action_configured: true,
      jail_active: true,
      actions_ok: true,
      currently_banned: 0,
      total_banned: 0,
      banned_ips: [],
      recent_log: ''
    }
  };
}

function snapshot(containers, extras) {
  return Object.assign({
    containers: containers,
    security: healthySecurity(),
    host_checks: []
  }, extras || {});
}

function namesOf(containers) {
  return containers.map(function (item) { return item.name; });
}

test('container catalog lists the stack in display order', function () {
  assert.deepEqual(CONTAINER_HEALTH_CATALOG, [
    { name: 'reverse-proxy', label: 'Reverse proxy (Caddy)', role: 'TLS termination & HTTP routing (:80, :443, Admin :2019)' },
    { name: 'fe', label: 'Frontend (Nginx SPA)', role: 'Static web UI bundle server (:80)' },
    { name: 'be', label: 'Backend API (Go)', role: 'REST API server & DB pool (:7070/api/public/health)' },
    { name: 'db', label: 'Database (PostgreSQL 18)', role: 'Primary relational store (:5432, pg_isready)' },
    { name: 'state', label: 'State store (Valkey 8)', role: 'In-memory sessions, cache & event streams (:6379)' },
    { name: 'fs', label: 'File storage (SeaweedFS)', role: 'Master (:9333), Filer (:8888) & S3 gateway (:8333)' },
    { name: 'worker', label: 'Background worker (Go)', role: 'Async job & event processor (:6060/health)' },
    { name: 'pgadmin', label: 'pgAdmin 4 (optional)', role: 'Web database administration tool (:5445 -> :80/misc/ping)', optional: true }
  ]);
});

test('credentials catalog lists the six secrets in canonical order', function () {
  assert.deepEqual(CREDENTIALS_CATALOG, [
    {
      id: 'postgres_superuser',
      container: 'db',
      container_label: 'Database (db)',
      key: 'APP_POSTGRES_PASSWORD',
      account: 'postgres',
      purpose: 'PostgreSQL superuser (break-glass local socket / podman exec, backups, migrations)'
    },
    {
      id: 'db_admin',
      container: 'db',
      container_label: 'Database (db) / pgAdmin',
      key: 'APP_ADMIN_DB_PASSWORD',
      account: 'evidba (pgAdmin: evidba@pgadmin.app)',
      purpose: 'Database administrator (DBA) for pgAdmin (port 5445) and external SQL clients'
    },
    {
      id: 'db_app_service',
      container: 'db',
      container_label: 'Database (db)',
      key: 'APP_DB_PASSWORD',
      account: 'app_service',
      purpose: 'Application service account used by backend (be) and worker to access schema app'
    },
    {
      id: 'valkey_password',
      container: 'state',
      container_label: 'State store (state / Valkey)',
      key: 'APP_VALKEY_PASSWORD',
      account: 'default (requirepass)',
      purpose: 'Valkey authentication password used by backend (be) and worker for sessions, caches, and event streams'
    },
    {
      id: 'fs_access_key',
      container: 'fs',
      container_label: 'File storage (fs / SeaweedFS)',
      key: 'APP_FS_ACCESS_KEY',
      account: 'S3 Access Key ID',
      purpose: 'SeaweedFS S3 API access key identifier mounted in fs_credentials and used by be and worker'
    },
    {
      id: 'fs_secret_key',
      container: 'fs',
      container_label: 'File storage (fs / SeaweedFS)',
      key: 'APP_FS_SECRET_KEY',
      account: 'S3 Secret Access Key',
      purpose: 'SeaweedFS S3 API secret key used by be and worker to sign presigned URLs and manage bucket objects'
    }
  ]);
});

test('a healthy container keeps catalog role and reports ok', function () {
  var normalized = normalizeHealthSnapshot(snapshot([
    container('be', {
      label: 'Custom backend',
      role: 'ignored raw role',
      status_text: 'Up 5 minutes',
      mem_percent: 12.5
    })
  ]));
  var be = normalized.containers[0];

  assert.equal(normalized.containers.length, 1);
  assert.equal(be.name, 'be');
  assert.equal(be.label, 'Custom backend');
  assert.equal(be.role, 'REST API server & DB pool (:7070/api/public/health)');
  assert.equal(be.optional, false);
  assert.equal(be.systemd_state, 'active');
  assert.equal(be.container_state, 'running');
  assert.equal(be.status_text, 'Up 5 minutes');
  assert.equal(be.health_status, 'healthy');
  assert.equal(be.failing_streak, 0);
  assert.equal(be.last_output, 'ok');
  assert.equal(be.quadlet_drift, false);
  assert.equal(be.mem_usage_bytes, 1048576);
  assert.equal(be.mem_limit_bytes, 10485760);
  assert.equal(be.mem_percent, 12.5);
  assert.deepEqual(be.probes, [{ id: 'ping', label: 'Ping', status: 'ok', detail: 'ok' }]);
  assert.equal(be.level, 'ok');
  assert.equal(be.badge_label, 'Healthy');
  assert.equal(be.diagnosis, '');
  assert.equal(normalized.security.ufw.level, 'ok');
  assert.equal(normalized.security.fail2ban.level, 'ok');
});

test('containers are ordered by the catalog and missing ones are not invented', function () {
  var normalized = normalizeHealthSnapshot(snapshot([
    container('worker'),
    null,
    container('sidecar', { label: 'Sidecar', role: 'extra', health_status: 'none' }),
    container('fe'),
    container('pgadmin')
  ]));

  assert.deepEqual(namesOf(normalized.containers), ['fe', 'worker', 'pgadmin', 'sidecar']);
  assert.equal(normalized.containers[0].label, 'Frontend (Nginx SPA)');
  assert.equal(normalized.containers[0].role, 'Static web UI bundle server (:80)');
  assert.equal(normalized.containers[2].optional, true);
  assert.equal(normalized.containers[2].label, 'pgAdmin 4 (optional)');
  assert.equal(normalized.containers[3].label, 'Sidecar');
  assert.equal(normalized.containers[3].role, 'extra');
  assert.equal(normalized.containers[3].optional, false);
  assert.equal(normalized.containers[3].level, 'ok');
});

test('blank container fields fall back to catalog and safe defaults', function () {
  var normalized = normalizeHealthSnapshot(snapshot([{
    name: 'fs',
    mem_usage_bytes: -5,
    mem_limit_bytes: 'nope',
    mem_percent: 140,
    failing_streak: -2,
    health_status: 'Healthy',
    last_output: '  spaced  ',
    probes: ['bad', { id: 's3', label: 'S3', status: 'maybe', detail: '  n/a  ' }]
  }]));
  var fs = normalized.containers[0];

  assert.equal(fs.label, 'File storage (SeaweedFS)');
  assert.equal(fs.systemd_state, 'unknown');
  assert.equal(fs.container_state, 'missing');
  assert.equal(fs.health_status, 'none');
  assert.equal(fs.failing_streak, 0);
  assert.equal(fs.last_output, 'spaced');
  assert.equal(fs.mem_usage_bytes, 0);
  assert.equal(fs.mem_limit_bytes, 0);
  assert.equal(fs.mem_percent, 100);
  assert.deepEqual(fs.probes, [{ id: 's3', label: 'S3', status: 'skip', detail: 'n/a' }]);
  assert.equal(fs.level, 'critical');
  assert.equal(fs.badge_label, 'Critical');
  assert.equal(fs.diagnosis, 'Service is unknown (container: missing).');

  var low = normalizeHealthSnapshot(snapshot([container('fe', { mem_percent: -4, failing_streak: 2.9 })]));
  assert.equal(low.containers[0].mem_percent, 0);
  assert.equal(low.containers[0].failing_streak, 2);
  assert.equal(low.containers[0].level, 'warning');
});

test('critical container levels follow service state, health, and failed probes', function () {
  var stopped = normalizeHealthSnapshot(snapshot([
    container('db', { systemd_state: 'inactive', container_state: 'exited', health_status: 'none', last_output: '' })
  ]));
  assert.equal(stopped.containers[0].level, 'critical');
  assert.equal(stopped.containers[0].diagnosis, 'Service is inactive (container: exited).');

  var unhealthy = normalizeHealthSnapshot(snapshot([
    container('be', { health_status: 'unhealthy', last_output: '  db ping failed  ' })
  ]));
  assert.equal(unhealthy.containers[0].level, 'critical');
  assert.equal(unhealthy.containers[0].last_output, 'db ping failed');
  assert.equal(unhealthy.containers[0].diagnosis, 'Healthcheck output: db ping failed');

  var bareUnhealthy = normalizeHealthSnapshot(snapshot([
    container('be', { health_status: 'unhealthy', last_output: '   ' })
  ]));
  assert.equal(bareUnhealthy.containers[0].diagnosis, 'Container health status is unhealthy.');

  var probed = normalizeHealthSnapshot(snapshot([
    container('fs', {
      health_status: 'unhealthy',
      last_output: 's3 down',
      probes: [
        { id: 'master', label: 'Master', status: 'ok', detail: 'up' },
        { id: 'filer', label: 'Filer', status: 'fail', detail: 'timeout' },
        { id: 's3', label: 'S3', status: 'fail', detail: '' }
      ]
    })
  ]));
  assert.equal(probed.containers[0].level, 'critical');
  assert.equal(probed.containers[0].diagnosis, 'Failed checks: Filer: timeout; S3.');

  var downWithOutput = normalizeHealthSnapshot(snapshot([
    container('worker', {
      systemd_state: 'failed',
      container_state: 'exited',
      health_status: 'unhealthy',
      last_output: 'loop'
    })
  ]));
  assert.equal(downWithOutput.containers[0].diagnosis, 'Healthcheck output: loop');
});

test('warning levels cover starting, quadlet drift, failing streak, and warn probes', function () {
  var starting = normalizeHealthSnapshot(snapshot([
    container('fe', { health_status: 'starting', last_output: '' })
  ]));
  assert.equal(starting.containers[0].level, 'warning');
  assert.equal(starting.containers[0].badge_label, 'Warning');
  assert.equal(starting.containers[0].diagnosis, 'Health check is still starting.');

  var drift = normalizeHealthSnapshot(snapshot([
    container('state', { quadlet_drift: true, health_status: 'healthy' })
  ]));
  assert.equal(drift.containers[0].level, 'warning');
  assert.equal(drift.containers[0].diagnosis, 'Running container HealthCmd does not match the current unit template.');

  var streak = normalizeHealthSnapshot(snapshot([
    container('db', { failing_streak: 3, health_status: 'healthy' })
  ]));
  assert.equal(streak.containers[0].level, 'warning');
  assert.equal(streak.containers[0].diagnosis, 'Health check failing streak is 3.');

  var warned = normalizeHealthSnapshot(snapshot([
    container('reverse-proxy', {
      probes: [
        { id: 'admin', label: 'Admin API', status: 'warn', detail: 'slow' },
        { id: 'skip-me', label: 'Skipped', status: 'skip', detail: 'no tls' }
      ]
    })
  ]));
  assert.equal(warned.containers[0].level, 'warning');
  assert.equal(warned.containers[0].diagnosis, 'Warnings: Admin API: slow.');

  var combined = normalizeHealthSnapshot(snapshot([
    container('worker', {
      health_status: 'starting',
      quadlet_drift: true,
      failing_streak: 1,
      probes: [{ id: 'health', label: 'Health', status: 'warn', detail: 'slow' }]
    })
  ]));
  assert.equal(combined.containers[0].level, 'warning');
  assert.equal(
    combined.containers[0].diagnosis,
    'Health check is still starting. Running container HealthCmd does not match the current unit template. Health check failing streak is 1. Warnings: Health: slow.'
  );
});

test('outdated quadlet quote syntax names the repair and any failed probe', function () {
  var quoted = 'Error: unterminated quoted string in HealthCmd';
  var driftOnly = normalizeHealthSnapshot(snapshot([
    container('fs', {
      quadlet_drift: true,
      health_status: 'healthy',
      last_output: quoted,
      probes: [{ id: 'master', label: 'Master', status: 'warn', detail: 'slow' }]
    })
  ]));
  assert.equal(driftOnly.containers[0].level, 'warning');
  assert.equal(driftOnly.containers[0].diagnosis, QUADLET_DRIFT_DIAGNOSIS);

  var driftAndFail = normalizeHealthSnapshot(snapshot([
    container('fs', {
      quadlet_drift: true,
      health_status: 'unhealthy',
      systemd_state: 'active',
      container_state: 'running',
      last_output: quoted,
      probes: [{ id: 's3', label: 'S3', status: 'fail', detail: '8333 refused' }]
    })
  ]));
  assert.equal(driftAndFail.containers[0].level, 'critical');
  assert.equal(
    driftAndFail.containers[0].diagnosis,
    'Outdated Quadlet HealthCmd quote syntax in running container. Failed checks: S3: 8333 refused.'
  );

  var phraseWithoutFlag = normalizeHealthSnapshot(snapshot([
    container('fs', { quadlet_drift: false, last_output: quoted, health_status: 'healthy' })
  ]));
  assert.equal(phraseWithoutFlag.containers[0].level, 'ok');
  assert.equal(phraseWithoutFlag.containers[0].diagnosis, '');
});

test('ufw level follows install, privilege, ports, and admin rules', function () {
  function ufw(overrides) {
    return normalizeHealthSnapshot(snapshot([], {
      security: { ufw: Object.assign({}, healthySecurity().ufw, overrides), fail2ban: healthySecurity().fail2ban }
    })).security.ufw;
  }

  assert.equal(ufw({ installed: false }).level, 'critical');
  assert.equal(ufw({ privileged_read: false, active: false, app_ports_ok: false }).level, 'warning');
  assert.equal(ufw({ active: false }).level, 'critical');
  assert.equal(ufw({ app_ports_ok: false, missing_ports: ['443', 9090] }).level, 'critical');
  assert.deepEqual(ufw({ app_ports_ok: false, missing_ports: ['443', 9090] }).missing_ports, ['443', '9090']);
  assert.equal(ufw({ admin_rules_ok: false }).level, 'warning');
  assert.equal(ufw({ app_ports_ok: null, admin_rules_ok: null, rules_summary: 12 }).level, 'ok');
  assert.equal(ufw({ app_ports_ok: null }).app_ports_ok, null);
  assert.equal(ufw({ rules_summary: 12 }).rules_summary, '12');

  var quiet = ufw({});
  assert.equal(quiet.level, 'ok');
  assert.equal(quiet.badge_label, undefined);
  assert.equal(quiet.admin_access_mode, 'subnet');
  assert.equal(quiet.admin_allowed, '10.0.0.0/8');
});

test('a privileged overlay replaces ufw and fail2ban and fills missing admin fields', function () {
  var base = {
    containers: [container('be')],
    security: {
      ufw: {
        privileged_read: false,
        installed: true,
        active: false,
        app_ports_ok: false,
        admin_access_mode: 'public',
        admin_allowed: ['10.1.0.5'],
        admin_rules_ok: true,
        rules_summary: 'unread'
      },
      fail2ban: {
        privileged_read: false,
        installed: true,
        service_active: true,
        kit_jail_present: true,
        action_configured: true
      }
    },
    host_checks: []
  };
  var overlay = {
    ufw: {
      privileged_read: true,
      installed: true,
      active: true,
      app_ports_ok: true,
      admin_rules_ok: true,
      rules_summary: 'ports open'
    },
    fail2ban: {
      privileged_read: true,
      installed: true,
      service_active: true,
      kit_jail_present: true,
      action_configured: true,
      jail_active: true,
      actions_ok: true,
      currently_banned: 2,
      total_banned: 5,
      banned_ips: ['203.0.113.8'],
      recent_log: 'banned 203.0.113.8'
    }
  };
  var merged = normalizeHealthSnapshot(base, overlay);

  assert.equal(merged.security.ufw.privileged_read, true);
  assert.equal(merged.security.ufw.active, true);
  assert.equal(merged.security.ufw.level, 'ok');
  assert.equal(merged.security.ufw.admin_access_mode, 'public');
  assert.deepEqual(merged.security.ufw.admin_allowed, ['10.1.0.5']);
  assert.equal(merged.security.ufw.rules_summary, 'ports open');
  assert.equal(merged.security.fail2ban.level, 'ok');
  assert.equal(merged.security.fail2ban.currently_banned, 2);
  assert.equal(merged.security.fail2ban.total_banned, 5);
  assert.deepEqual(merged.security.fail2ban.banned_ips, ['203.0.113.8']);
  assert.equal(merged.security.fail2ban.recent_log, 'banned 203.0.113.8');
  assert.equal(base.security.ufw.privileged_read, false);

  var ignored = normalizeHealthSnapshot(base, {
    ufw: { privileged_read: false, installed: true, active: true, app_ports_ok: true },
    fail2ban: { privileged_read: false, installed: true, service_active: false }
  });
  assert.equal(ignored.security.ufw.privileged_read, false);
  assert.equal(ignored.security.ufw.active, false);
  assert.equal(ignored.security.ufw.level, 'warning');
  assert.equal(ignored.security.fail2ban.service_active, true);
  assert.equal(ignored.security.fail2ban.level, 'warning');

  var nested = normalizeHealthSnapshot(base, {
    security: {
      ufw: {
        privileged_read: true,
        installed: true,
        active: false,
        app_ports_ok: true,
        admin_rules_ok: true
      }
    }
  });
  assert.equal(nested.security.ufw.privileged_read, true);
  assert.equal(nested.security.ufw.active, false);
  assert.equal(nested.security.ufw.level, 'critical');
  assert.equal(nested.security.ufw.admin_access_mode, 'public');
  assert.equal(nested.security.fail2ban.privileged_read, false);
  assert.equal(nested.security.fail2ban.level, 'warning');
});

test('fail2ban level follows install, service, jail, and privilege', function () {
  function jail(overrides) {
    return normalizeHealthSnapshot(snapshot([], {
      security: { ufw: healthySecurity().ufw, fail2ban: Object.assign({}, healthySecurity().fail2ban, overrides) }
    })).security.fail2ban;
  }

  assert.equal(jail({ installed: false, privileged_read: false }).level, 'critical');
  assert.equal(jail({ service_active: false, privileged_read: false }).level, 'critical');
  assert.equal(jail({ kit_jail_present: false }).level, 'critical');
  assert.equal(jail({ action_configured: false }).level, 'critical');
  assert.equal(jail({ jail_active: false }).level, 'critical');
  assert.equal(jail({ actions_ok: false }).level, 'critical');
  assert.equal(jail({ privileged_read: false, jail_active: false, actions_ok: false }).level, 'warning');
  var unreadJail = jail({ privileged_read: false, jail_active: null, actions_ok: null, currently_banned: -3 });
  assert.equal(unreadJail.level, 'warning');
  assert.equal(unreadJail.currently_banned, 0);
  assert.equal(jail({ jail_active: null, actions_ok: null }).level, 'ok');
  assert.equal(jail({}).level, 'ok');
});

test('host checks keep repairability and map status to a level', function () {
  var normalized = normalizeHealthSnapshot(snapshot([], {
    host_checks: [
      { id: 'linger', label: 'Linger', status: 'fail', detail: '  disabled  ', repairable: true },
      { id: 'tls_cert', label: 'TLS certificate', status: 'warn', detail: 'expires soon', repairable: false },
      { id: 'podman_socket', label: 'Podman socket', status: 'ok', detail: 'active', repairable: true },
      { id: 'journald_limits', label: 'Journal limits', status: 'bad', detail: 'unparsed', repairable: 1 },
      'skip'
    ]
  }));

  assert.deepEqual(normalized.host_checks, [
    { id: 'linger', label: 'Linger', status: 'fail', level: 'critical', detail: 'disabled', repairable: true },
    { id: 'tls_cert', label: 'TLS certificate', status: 'warn', level: 'warning', detail: 'expires soon', repairable: false },
    { id: 'podman_socket', label: 'Podman socket', status: 'ok', level: 'ok', detail: 'active', repairable: true },
    { id: 'journald_limits', label: 'Journal limits', status: 'warn', level: 'warning', detail: 'unparsed', repairable: false }
  ]);
});

test('a missing snapshot reports firewall and fail2ban as not installed', function () {
  var normalized = normalizeHealthSnapshot(null);
  assert.deepEqual(normalized.containers, []);
  assert.deepEqual(normalized.host_checks, []);
  assert.equal(normalized.security.ufw.installed, false);
  assert.equal(normalized.security.ufw.privileged_read, false);
  assert.equal(normalized.security.ufw.level, 'critical');
  assert.equal(normalized.security.fail2ban.installed, false);
  assert.equal(normalized.security.fail2ban.level, 'critical');

  var alerts = deriveHealthAlerts(normalized);
  assert.equal(alerts.overallLevel, 'critical');
  assert.deepEqual(alerts.failingHostChecks, ['ufw', 'fail2ban']);
  assert.equal(alerts.needsStackRestart, false);
  assert.equal(alerts.needsHostRepair, true);
  assert.equal(alerts.bannerMessage, 'Host checks need attention: ufw and fail2ban. Use "Repair Host Issues" to fix.');
});

test('deriveHealthAlerts stays quiet when every check is healthy', function () {
  var alerts = deriveHealthAlerts(normalizeHealthSnapshot(snapshot([
    container('fe'),
    container('be'),
    container('db')
  ], {
    host_checks: [{ id: 'linger', label: 'Linger', status: 'ok', detail: 'enabled', repairable: true }]
  })));

  assert.equal(alerts.overallLevel, 'ok');
  assert.deepEqual(alerts.unhealthyContainers, []);
  assert.deepEqual(alerts.warningContainers, []);
  assert.deepEqual(alerts.failingHostChecks, []);
  assert.equal(alerts.needsStackRestart, false);
  assert.equal(alerts.needsHostRepair, false);
  assert.equal(alerts.bannerMessage, '');
  assert.deepEqual(deriveHealthAlerts(null), {
    overallLevel: 'ok',
    unhealthyContainers: [],
    warningContainers: [],
    failingHostChecks: [],
    needsStackRestart: false,
    needsHostRepair: false,
    bannerMessage: ''
  });
});

test('deriveHealthAlerts names unhealthy containers and the stack restart', function () {
  var alerts = deriveHealthAlerts(normalizeHealthSnapshot(snapshot([
    container('be', { health_status: 'unhealthy', last_output: 'down' }),
    container('worker', { systemd_state: 'inactive', container_state: 'exited', health_status: 'none', last_output: '' }),
    container('fe', { health_status: 'starting' }),
    container('db')
  ])));

  assert.equal(alerts.overallLevel, 'critical');
  assert.deepEqual(alerts.unhealthyContainers, ['be', 'worker']);
  assert.deepEqual(alerts.warningContainers, ['fe']);
  assert.equal(alerts.needsStackRestart, true);
  assert.equal(alerts.needsHostRepair, false);
  assert.equal(
    alerts.bannerMessage,
    'be and worker are unhealthy, fe needs attention. Use "Re-render Units & Restart Stack" to fix.'
  );
});

test('quadlet drift requests a stack restart without marking the container critical', function () {
  var alerts = deriveHealthAlerts(normalizeHealthSnapshot(snapshot([
    container('fs', { quadlet_drift: true })
  ])));

  assert.equal(alerts.overallLevel, 'warning');
  assert.deepEqual(alerts.unhealthyContainers, []);
  assert.deepEqual(alerts.warningContainers, ['fs']);
  assert.equal(alerts.needsStackRestart, true);
  assert.equal(alerts.needsHostRepair, false);
  assert.equal(alerts.bannerMessage, 'fs needs attention. Use "Re-render Units & Restart Stack" to fix.');
});

test('a starting container is a warning with no repair button', function () {
  var alerts = deriveHealthAlerts(normalizeHealthSnapshot(snapshot([
    container('fe', { health_status: 'starting', last_output: '' })
  ])));

  assert.equal(alerts.overallLevel, 'warning');
  assert.equal(alerts.needsStackRestart, false);
  assert.equal(alerts.needsHostRepair, false);
  assert.equal(alerts.bannerMessage, 'fe needs attention.');
});

test('host repair is requested only for repairable checks and real firewall issues', function () {
  var repairable = deriveHealthAlerts(normalizeHealthSnapshot(snapshot([container('be')], {
    host_checks: [
      { id: 'linger', label: 'Linger', status: 'fail', detail: 'off', repairable: true },
      { id: 'rootless_ports', label: 'Rootless ports', status: 'warn', detail: 'high', repairable: true }
    ]
  })));
  assert.equal(repairable.overallLevel, 'critical');
  assert.deepEqual(repairable.failingHostChecks, ['Linger', 'Rootless ports']);
  assert.equal(repairable.needsStackRestart, false);
  assert.equal(repairable.needsHostRepair, true);
  assert.equal(
    repairable.bannerMessage,
    'Host checks need attention: Linger and Rootless ports. Use "Repair Host Issues" to fix.'
  );

  var observeOnly = deriveHealthAlerts(normalizeHealthSnapshot(snapshot([container('be')], {
    host_checks: [{ id: 'tls_cert', label: 'TLS certificate', status: 'warn', detail: 'soon', repairable: false }]
  })));
  assert.equal(observeOnly.overallLevel, 'warning');
  assert.deepEqual(observeOnly.failingHostChecks, ['TLS certificate']);
  assert.equal(observeOnly.needsHostRepair, false);
  assert.equal(observeOnly.bannerMessage, 'Host checks need attention: TLS certificate.');

  var unknownUfw = deriveHealthAlerts(normalizeHealthSnapshot(snapshot([container('be')], {
    security: {
      ufw: { privileged_read: false, installed: true, active: true, app_ports_ok: true, admin_rules_ok: true },
      fail2ban: healthySecurity().fail2ban
    }
  })));
  assert.equal(unknownUfw.overallLevel, 'warning');
  assert.deepEqual(unknownUfw.failingHostChecks, []);
  assert.equal(unknownUfw.needsHostRepair, false);
  assert.equal(unknownUfw.bannerMessage, 'UFW status is unknown without administrative access.');

  var adminRules = deriveHealthAlerts(normalizeHealthSnapshot(snapshot([container('be')], {
    security: {
      ufw: { privileged_read: false, installed: true, admin_rules_ok: false },
      fail2ban: healthySecurity().fail2ban
    }
  })));
  assert.equal(adminRules.overallLevel, 'warning');
  assert.deepEqual(adminRules.failingHostChecks, ['ufw']);
  assert.equal(adminRules.needsHostRepair, true);
  assert.equal(adminRules.bannerMessage, 'Host checks need attention: ufw. Use "Repair Host Issues" to fix.');

  var unknownJail = deriveHealthAlerts(normalizeHealthSnapshot(snapshot([container('be')], {
    security: {
      ufw: healthySecurity().ufw,
      fail2ban: {
        privileged_read: false,
        installed: true,
        service_active: true,
        kit_jail_present: true,
        action_configured: true
      }
    }
  })));
  assert.equal(unknownJail.overallLevel, 'warning');
  assert.deepEqual(unknownJail.failingHostChecks, []);
  assert.equal(unknownJail.needsHostRepair, false);
  assert.equal(unknownJail.bannerMessage, 'Fail2ban status is unknown without administrative access.');
});

test('stack and host problems name both action buttons', function () {
  var alerts = deriveHealthAlerts(normalizeHealthSnapshot(snapshot([
    container('db', { health_status: 'unhealthy', last_output: 'ready failed' }),
    container('state', { quadlet_drift: true }),
    container('fs', { failing_streak: 2 })
  ], {
    host_checks: [{ id: 'linger', label: 'Linger', status: 'warn', detail: 'off', repairable: true }],
    security: {
      ufw: { privileged_read: true, installed: true, active: false, app_ports_ok: true, admin_rules_ok: true },
      fail2ban: healthySecurity().fail2ban
    }
  })));

  assert.equal(alerts.overallLevel, 'critical');
  assert.deepEqual(alerts.unhealthyContainers, ['db']);
  assert.deepEqual(alerts.warningContainers, ['state', 'fs']);
  assert.deepEqual(alerts.failingHostChecks, ['Linger', 'ufw']);
  assert.equal(alerts.needsStackRestart, true);
  assert.equal(alerts.needsHostRepair, true);
  assert.equal(
    alerts.bannerMessage,
    'db is unhealthy, state and fs need attention. Host checks need attention: Linger and ufw. Use "Re-render Units & Restart Stack" and "Repair Host Issues" to fix.'
  );
});

test('three unhealthy containers are listed with a serial comma', function () {
  var alerts = deriveHealthAlerts(normalizeHealthSnapshot(snapshot([
    container('worker', { container_state: 'exited', systemd_state: 'inactive', health_status: 'none', last_output: '' }),
    container('be', { health_status: 'unhealthy', last_output: 'down' }),
    container('db', { systemd_state: 'failed', container_state: 'missing', health_status: 'none', last_output: '' })
  ])));

  assert.deepEqual(alerts.unhealthyContainers, ['be', 'db', 'worker']);
  assert.equal(
    alerts.bannerMessage,
    'be, db, and worker are unhealthy. Use "Re-render Units & Restart Stack" to fix.'
  );
});

test('normalizeSecretsPayload keeps catalog order and hides values until unlock', function () {
  var locked = normalizeSecretsPayload(null);
  assert.equal(locked.unlocked, false);
  assert.equal(locked.items.length, 6);
  assert.equal(locked.items[0].id, 'postgres_superuser');
  assert.equal(locked.items[0].value, '');
  assert.equal(locked.items[0].hasValue, false);
  assert.equal(locked.items[0].key, 'APP_POSTGRES_PASSWORD');
  assert.equal(locked.items[5].id, 'fs_secret_key');
  assert.equal(locked.items[5].hasValue, false);

  var rejected = normalizeSecretsPayload({
    status: 'error',
    secrets: [{ id: 'postgres_superuser', value: 'should-stay-hidden' }]
  });
  assert.equal(rejected.unlocked, false);
  assert.equal(rejected.items[0].value, '');
  assert.equal(rejected.items[0].hasValue, false);

  var unlocked = normalizeSecretsPayload({
    status: 'ok',
    secrets: [
      { key: 'APP_FS_SECRET_KEY', value: 'secret-key' },
      { id: 'postgres_superuser', key: 'APP_POSTGRES_PASSWORD', value: 'super' },
      { id: 'db_app_service', value: '' },
      { key: 'APP_VALKEY_PASSWORD', value: 'valkey' },
      { id: 'fs_access_key', value: 'access-key' }
    ]
  });
  assert.equal(unlocked.unlocked, true);
  assert.deepEqual(unlocked.items.map(function (item) { return item.id; }), [
    'postgres_superuser',
    'db_admin',
    'db_app_service',
    'valkey_password',
    'fs_access_key',
    'fs_secret_key'
  ]);
  assert.equal(unlocked.items[0].value, 'super');
  assert.equal(unlocked.items[0].hasValue, true);
  assert.equal(unlocked.items[0].account, 'postgres');
  assert.equal(unlocked.items[1].value, '');
  assert.equal(unlocked.items[1].hasValue, false);
  assert.equal(unlocked.items[1].container_label, 'Database (db) / pgAdmin');
  assert.equal(unlocked.items[2].value, '');
  assert.equal(unlocked.items[2].hasValue, false);
  assert.equal(unlocked.items[3].value, 'valkey');
  assert.equal(unlocked.items[3].hasValue, true);
  assert.equal(unlocked.items[3].container, 'state');
  assert.equal(unlocked.items[4].value, 'access-key');
  assert.equal(unlocked.items[5].value, 'secret-key');
  assert.equal(unlocked.items[5].purpose, CREDENTIALS_CATALOG[5].purpose);

  var emptyOk = normalizeSecretsPayload({ status: 'ok' });
  assert.equal(emptyOk.unlocked, true);
  assert.equal(emptyOk.items[0].hasValue, false);
  assert.equal(emptyOk.items[4].key, 'APP_FS_ACCESS_KEY');
});

test('rules summaries, fail2ban logs, and secret accounts accept live health-status shapes', function () {
  var normalized = normalizeHealthSnapshot(snapshot([], {
    security: {
      ufw: Object.assign({}, healthySecurity().ufw, {
        rules_summary: ['80/tcp ALLOW', null, '443/tcp ALLOW']
      }),
      fail2ban: Object.assign({}, healthySecurity().fail2ban, {
        recent_log: ['2026-01-01 Ban 203.0.113.8', '2026-01-01 Unban 203.0.113.8']
      })
    }
  }));
  assert.equal(normalized.security.ufw.rules_summary, '80/tcp ALLOW\n443/tcp ALLOW');
  assert.equal(
    normalized.security.fail2ban.recent_log,
    '2026-01-01 Ban 203.0.113.8\n2026-01-01 Unban 203.0.113.8'
  );

  var empty = normalizeHealthSnapshot(snapshot([], {
    security: {
      ufw: Object.assign({}, healthySecurity().ufw, { rules_summary: [] }),
      fail2ban: Object.assign({}, healthySecurity().fail2ban, { recent_log: [] })
    }
  }));
  assert.equal(empty.security.ufw.rules_summary, '');
  assert.equal(empty.security.fail2ban.recent_log, '');

  var secrets = normalizeSecretsPayload({
    status: 'ok',
    secrets: [{
      id: 'db_admin',
      account: '  liveadmin (pgAdmin: live@pgadmin.app)  ',
      value: 'db-secret'
    }]
  });
  assert.equal(secrets.items[1].account, 'liveadmin (pgAdmin: live@pgadmin.app)');
  assert.equal(secrets.items[1].value, 'db-secret');
  assert.equal(secrets.items[0].account, 'postgres');

  var blankAccount = normalizeSecretsPayload({
    status: 'ok',
    secrets: [{ id: 'db_admin', account: '   ', value: 'x' }]
  });
  assert.equal(blankAccount.items[1].account, CREDENTIALS_CATALOG[1].account);
});

test('a stopped optional pgAdmin is on-demand and does not raise an alert', function () {
  var normalized = normalizeHealthSnapshot(snapshot([
    container('be'),
    container('pgadmin', {
      systemd_state: 'inactive',
      container_state: 'exited',
      health_status: 'none',
      last_output: '',
      probes: []
    })
  ]));
  var pg = normalized.containers[1];
  var alerts;

  assert.equal(pg.optional, true);
  assert.equal(pg.level, 'stopped');
  assert.equal(pg.badge_label, 'Stopped (on-demand)');
  assert.equal(pg.diagnosis, '');
  assert.deepEqual(pg.runtime_badge, { state: 'stopped', label: 'Stopped' });

  alerts = deriveHealthAlerts(normalized);
  assert.equal(alerts.overallLevel, 'ok');
  assert.deepEqual(alerts.unhealthyContainers, []);
  assert.deepEqual(alerts.warningContainers, []);
  assert.equal(alerts.needsStackRestart, false);
  assert.equal(alerts.bannerMessage, '');
});

test('a failed or unhealthy pgAdmin stays critical', function () {
  var failed = normalizeHealthSnapshot(snapshot([
    container('pgadmin', { systemd_state: 'failed', container_state: 'exited', health_status: 'none', last_output: '' })
  ]));
  assert.equal(failed.containers[0].level, 'critical');
  assert.equal(failed.containers[0].badge_label, 'Critical');
  assert.deepEqual(failed.containers[0].runtime_badge, { state: 'failed', label: 'Failed' });
  assert.equal(failed.containers[0].diagnosis, 'Service is failed (container: exited).');

  var unhealthy = normalizeHealthSnapshot(snapshot([
    container('pgadmin', { health_status: 'unhealthy', last_output: 'ping failed' })
  ]));
  assert.equal(unhealthy.containers[0].level, 'critical');
  assert.equal(unhealthy.containers[0].runtime_badge.state, 'running');
  assert.equal(unhealthy.containers[0].diagnosis, 'Healthcheck output: ping failed');
});

test('cpu, disk, and runtime badge normalize on a running container', function () {
  var normalized = normalizeHealthSnapshot(snapshot([
    container('db', {
      cpu_percent: 250.5,
      disk_usage_bytes: 80000000,
      disk_source: '  db_data volume  ',
      mem_percent: 12
    })
  ]));
  var db = normalized.containers[0];

  assert.equal(db.cpu_percent, 250.5);
  assert.equal(db.disk_usage_bytes, 80000000);
  assert.equal(db.disk_source, 'db_data volume');
  assert.equal(db.mem_percent, 12);
  assert.deepEqual(db.runtime_badge, { state: 'running', label: 'Running' });
  assert.equal(db.level, 'ok');

  var blank = normalizeHealthSnapshot(snapshot([container('fe', { cpu_percent: -3, disk_usage_bytes: 'nope' })]));
  assert.equal(blank.containers[0].cpu_percent, 0);
  assert.equal(blank.containers[0].disk_usage_bytes, 0);
  assert.equal(blank.containers[0].disk_source, '');
});

test('browser globals expose the helpers next to module.exports', function () {
  var sandbox = { module: { exports: {} }, window: {} };
  var code = fs.readFileSync(path.join(__dirname, 'helper.health.status.js'), 'utf8');
  vm.runInNewContext(code, sandbox);
  assert.equal(typeof sandbox.window.normalizeHealthSnapshot, 'function');
  assert.equal(typeof sandbox.window.deriveHealthAlerts, 'function');
  assert.equal(typeof sandbox.window.normalizeSecretsPayload, 'function');
  assert.equal(sandbox.window.CONTAINER_HEALTH_CATALOG.length, 8);
  assert.equal(sandbox.window.CONTAINER_HEALTH_CATALOG[0].name, 'reverse-proxy');
  assert.equal(sandbox.window.CONTAINER_HEALTH_CATALOG[7].name, 'pgadmin');
  assert.equal(sandbox.window.CONTAINER_HEALTH_CATALOG[7].optional, true);
  assert.equal(sandbox.window.CREDENTIALS_CATALOG.length, 6);
  assert.equal(sandbox.window.CREDENTIALS_CATALOG[0].id, 'postgres_superuser');
  assert.equal(typeof sandbox.module.exports.normalizeHealthSnapshot, 'function');
  assert.equal(sandbox.module.exports.CONTAINER_HEALTH_CATALOG, sandbox.window.CONTAINER_HEALTH_CATALOG);
  assert.equal(sandbox.module.exports.CREDENTIALS_CATALOG, sandbox.window.CREDENTIALS_CATALOG);
});
