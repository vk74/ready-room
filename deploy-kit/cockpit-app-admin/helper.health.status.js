/* Version: 0.28.12
 * Purpose: Pure health-status helpers for the Cockpit App Status panel.
 * Normalizes container, UFW, fail2ban, and host-check snapshots, merges a
 * privileged host overlay, derives the summary banner, and maps the
 * Passwords & Secrets catalog. No host calls.
 * Classic browser script; Node tests read it through module.exports.
 * File: helper.health.status.js
 *
 * Changes in v0.28.12:
 * - A stopped optional container (pgAdmin left off on purpose) is level stopped, not critical, and does not request a stack restart.
 * - Each container carries cpu_percent, disk_usage_bytes, disk_source, and runtime_badge.
 *
 * Changes in v0.28.11:
 * - CONTAINER_HEALTH_CATALOG lists the eight stack containers in display order. pgAdmin is optional.
 * - CREDENTIALS_CATALOG lists the six container credentials for the Passwords & Secrets block.
 * - normalizeHealthSnapshot maps containers, merges a privileged UFW and fail2ban read, and normalizes host checks.
 * - deriveHealthAlerts reports the overall level, the containers and host checks that need attention, and which action fixes them.
 * - normalizeSecretsPayload returns locked placeholders or unlocked values in catalog order.
 * - UFW rules and fail2ban log lines accept a string or a string array. A live secret account replaces the catalog account.
 */

var CONTAINER_HEALTH_CATALOG = [
  { name: 'reverse-proxy', label: 'Reverse proxy (Caddy)', role: 'TLS termination & HTTP routing (:80, :443, Admin :2019)' },
  { name: 'fe', label: 'Frontend (Nginx SPA)', role: 'Static web UI bundle server (:80)' },
  { name: 'be', label: 'Backend API (Go)', role: 'REST API server & DB pool (:7070/api/public/health)' },
  { name: 'db', label: 'Database (PostgreSQL 18)', role: 'Primary relational store (:5432, pg_isready)' },
  { name: 'state', label: 'State store (Valkey 8)', role: 'In-memory sessions, cache & event streams (:6379)' },
  { name: 'fs', label: 'File storage (SeaweedFS)', role: 'Master (:9333), Filer (:8888) & S3 gateway (:8333)' },
  { name: 'worker', label: 'Background worker (Go)', role: 'Async job & event processor (:6060/health)' },
  { name: 'pgadmin', label: 'pgAdmin 4 (optional)', role: 'Web database administration tool (:5445 -> :80/misc/ping)', optional: true }
];

var CREDENTIALS_CATALOG = [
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
];

var HEALTH_STATUSES = { healthy: true, unhealthy: true, starting: true, none: true };
var PROBE_STATUSES = { ok: true, fail: true, warn: true, skip: true };
var HOST_STATUSES = { ok: true, warn: true, fail: true };
var QUADLET_QUOTE_MARK = 'unterminated quoted string';
var QUADLET_DRIFT_DIAGNOSIS = 'Outdated Quadlet HealthCmd quote syntax in running container. All internal probes are reachable — click "Re-render Units & Restart Stack" to fix.';
var STACK_RESTART_ACTION = 'Re-render Units & Restart Stack';
var HOST_REPAIR_ACTION = 'Repair Host Issues';

function isPlainObject(value) {
  return value != null && typeof value === 'object' && !Array.isArray(value);
}

function asString(value) {
  if (value == null) return '';
  return String(value);
}

function hasOwn(obj, key) {
  return Object.prototype.hasOwnProperty.call(obj, key);
}

function toNonNegInt(value) {
  var n = Number(value);
  if (typeof n !== 'number' || !isFinite(n) || n < 0) return 0;
  return Math.floor(n);
}

function clampPercent(value) {
  var n = Number(value);
  if (typeof n !== 'number' || !isFinite(n) || n < 0) return 0;
  if (n > 100) return 100;
  return n;
}

function toNonNegNumber(value) {
  var n = Number(value);
  if (typeof n !== 'number' || !isFinite(n) || n < 0) return 0;
  return n;
}

function triBool(value) {
  if (value === true) return true;
  if (value === false) return false;
  return null;
}

function stringArray(value) {
  var out = [];
  var i;
  if (!Array.isArray(value)) return out;
  for (i = 0; i < value.length; i++) {
    if (value[i] == null) continue;
    out.push(String(value[i]));
  }
  return out;
}

function linesText(value) {
  if (Array.isArray(value)) return stringArray(value).join('\n');
  return asString(value);
}

function catalogEntry(name) {
  var i;
  for (i = 0; i < CONTAINER_HEALTH_CATALOG.length; i++) {
    if (CONTAINER_HEALTH_CATALOG[i].name === name) return CONTAINER_HEALTH_CATALOG[i];
  }
  return null;
}

function catalogIndex(name) {
  var i;
  for (i = 0; i < CONTAINER_HEALTH_CATALOG.length; i++) {
    if (CONTAINER_HEALTH_CATALOG[i].name === name) return i;
  }
  return CONTAINER_HEALTH_CATALOG.length;
}

function probesWithStatus(probes, status) {
  var out = [];
  var i;
  for (i = 0; i < probes.length; i++) {
    if (probes[i].status === status) out.push(probes[i]);
  }
  return out;
}

function formatProbeList(probes) {
  var parts = [];
  var i;
  var probe;
  var name;
  for (i = 0; i < probes.length; i++) {
    probe = probes[i];
    name = probe.label !== '' ? probe.label : probe.id;
    if (probe.detail !== '') parts.push(name + ': ' + probe.detail);
    else parts.push(name);
  }
  return parts.join('; ');
}

function optionalStopped(container) {
  return container.optional === true &&
    container.systemd_state === 'inactive' &&
    container.container_state !== 'running';
}

function runtimeBadge(container) {
  var systemd = container.systemd_state;
  var run = container.container_state;
  if (run === 'running') return { state: 'running', label: 'Running' };
  if (systemd === 'activating' || run === 'created' || run === 'starting') {
    return { state: 'starting', label: 'Starting' };
  }
  if (systemd === 'failed') return { state: 'failed', label: 'Failed' };
  if (systemd === 'inactive' && run !== 'running') return { state: 'stopped', label: 'Stopped' };
  if (systemd !== 'active' || run !== 'running') return { state: 'failed', label: 'Failed' };
  return { state: 'running', label: 'Running' };
}

function containerLevel(container) {
  if (optionalStopped(container)) return 'stopped';
  if (container.systemd_state !== 'active' ||
      container.container_state !== 'running' ||
      container.health_status === 'unhealthy' ||
      probesWithStatus(container.probes, 'fail').length > 0) {
    return 'critical';
  }
  if (container.health_status === 'starting' ||
      container.quadlet_drift === true ||
      container.failing_streak > 0 ||
      probesWithStatus(container.probes, 'warn').length > 0) {
    return 'warning';
  }
  return 'ok';
}

function badgeForLevel(level) {
  if (level === 'critical') return 'Critical';
  if (level === 'warning') return 'Warning';
  if (level === 'stopped') return 'Stopped (on-demand)';
  return 'Healthy';
}

function containerDiagnosis(container) {
  var failed;
  var warnings;
  var parts;
  if (container.level === 'ok' || container.level === 'stopped') return '';
  failed = probesWithStatus(container.probes, 'fail');
  if (container.quadlet_drift === true && container.last_output.indexOf(QUADLET_QUOTE_MARK) !== -1) {
    if (failed.length > 0) {
      return 'Outdated Quadlet HealthCmd quote syntax in running container. Failed checks: ' + formatProbeList(failed) + '.';
    }
    return QUADLET_DRIFT_DIAGNOSIS;
  }
  if (failed.length > 0) return 'Failed checks: ' + formatProbeList(failed) + '.';
  if (container.health_status === 'unhealthy' && container.last_output !== '') {
    return 'Healthcheck output: ' + container.last_output;
  }
  if (container.systemd_state !== 'active' || container.container_state !== 'running') {
    return 'Service is ' + container.systemd_state + ' (container: ' + container.container_state + ').';
  }
  parts = [];
  if (container.health_status === 'unhealthy') parts.push('Container health status is unhealthy.');
  if (container.health_status === 'starting') parts.push('Health check is still starting.');
  if (container.quadlet_drift === true) parts.push('Running container HealthCmd does not match the current unit template.');
  if (container.failing_streak > 0) parts.push('Health check failing streak is ' + container.failing_streak + '.');
  warnings = probesWithStatus(container.probes, 'warn');
  if (warnings.length > 0) parts.push('Warnings: ' + formatProbeList(warnings) + '.');
  if (parts.length > 0) return parts.join(' ');
  return 'Container needs attention.';
}

function normalizeProbes(rawProbes) {
  var out = [];
  var i;
  var probe;
  var status;
  if (!Array.isArray(rawProbes)) return out;
  for (i = 0; i < rawProbes.length; i++) {
    probe = rawProbes[i];
    if (!isPlainObject(probe)) continue;
    status = asString(probe.status);
    if (!PROBE_STATUSES[status]) status = 'skip';
    out.push({
      id: asString(probe.id),
      label: asString(probe.label),
      status: status,
      detail: asString(probe.detail).trim()
    });
  }
  return out;
}

function normalizeContainer(raw) {
  var source = raw || {};
  var name = asString(source.name);
  var entry = catalogEntry(name);
  var label = asString(source.label);
  var healthStatus = asString(source.health_status);
  var container;
  if (label === '' && entry) label = entry.label;
  if (!HEALTH_STATUSES[healthStatus]) healthStatus = 'none';
  container = {
    name: name,
    label: label,
    role: entry ? entry.role : asString(source.role),
    optional: !!(entry && entry.optional === true),
    systemd_state: asString(source.systemd_state) !== '' ? asString(source.systemd_state) : 'unknown',
    container_state: asString(source.container_state) !== '' ? asString(source.container_state) : 'missing',
    status_text: asString(source.status_text),
    health_status: healthStatus,
    failing_streak: toNonNegInt(source.failing_streak),
    last_output: asString(source.last_output).trim(),
    quadlet_drift: source.quadlet_drift === true,
    mem_usage_bytes: toNonNegInt(source.mem_usage_bytes),
    mem_limit_bytes: toNonNegInt(source.mem_limit_bytes),
    mem_percent: clampPercent(source.mem_percent),
    cpu_percent: toNonNegNumber(source.cpu_percent),
    disk_usage_bytes: toNonNegInt(source.disk_usage_bytes),
    disk_source: asString(source.disk_source).trim(),
    probes: normalizeProbes(source.probes)
  };
  container.level = containerLevel(container);
  container.badge_label = badgeForLevel(container.level);
  container.runtime_badge = runtimeBadge(container);
  container.diagnosis = containerDiagnosis(container);
  return container;
}

function normalizeContainers(rawContainers) {
  var rows = [];
  var i;
  var sorted;
  if (!Array.isArray(rawContainers)) return [];
  for (i = 0; i < rawContainers.length; i++) {
    if (!isPlainObject(rawContainers[i])) continue;
    rows.push({
      item: rawContainers[i],
      index: i,
      order: catalogIndex(asString(rawContainers[i].name))
    });
  }
  rows.sort(function (a, b) {
    if (a.order !== b.order) return a.order - b.order;
    return a.index - b.index;
  });
  sorted = [];
  for (i = 0; i < rows.length; i++) sorted.push(normalizeContainer(rows[i].item));
  return sorted;
}

function blockFrom(security, key) {
  if (!isPlainObject(security) || !isPlainObject(security[key])) return {};
  return security[key];
}

function privilegedBlock(overlay, key) {
  if (!isPlainObject(overlay)) return null;
  if (isPlainObject(overlay[key]) && overlay[key].privileged_read === true) return overlay[key];
  if (isPlainObject(overlay.security) &&
      isPlainObject(overlay.security[key]) &&
      overlay.security[key].privileged_read === true) {
    return overlay.security[key];
  }
  return null;
}

function mergePrivilegedUfw(base, over) {
  var keys = [
    'privileged_read',
    'installed',
    'active',
    'app_ports_ok',
    'missing_ports',
    'admin_access_mode',
    'admin_allowed',
    'admin_rules_ok',
    'rules_summary'
  ];
  var merged = {};
  var i;
  var key;
  for (i = 0; i < keys.length; i++) {
    key = keys[i];
    if (hasOwn(over, key)) merged[key] = over[key];
  }
  if (!hasOwn(merged, 'admin_access_mode') || merged.admin_access_mode == null || merged.admin_access_mode === '') {
    if (hasOwn(base, 'admin_access_mode')) merged.admin_access_mode = base.admin_access_mode;
  }
  if (!hasOwn(merged, 'admin_allowed') || merged.admin_allowed == null) {
    if (hasOwn(base, 'admin_allowed')) merged.admin_allowed = base.admin_allowed;
  }
  return merged;
}

function selectSecurityBlock(rawSnapshot, overlay, key) {
  var base = blockFrom(rawSnapshot && rawSnapshot.security, key);
  var over = privilegedBlock(overlay, key);
  if (!over) return base;
  if (key === 'ufw') return mergePrivilegedUfw(base, over);
  return over;
}

function ufwLevel(source) {
  var installed = source.installed === true;
  var privileged = source.privileged_read === true;
  if (!installed) return 'critical';
  if (!privileged) return 'warning';
  if (source.active !== true || source.app_ports_ok === false) return 'critical';
  if (source.admin_rules_ok === false) return 'warning';
  return 'ok';
}

function normalizeUfw(source) {
  var src = isPlainObject(source) ? source : {};
  return {
    privileged_read: src.privileged_read === true,
    installed: src.installed === true,
    active: src.active === true,
    app_ports_ok: triBool(src.app_ports_ok),
    missing_ports: stringArray(src.missing_ports),
    admin_access_mode: asString(src.admin_access_mode),
    admin_allowed: hasOwn(src, 'admin_allowed') && src.admin_allowed != null ? src.admin_allowed : null,
    admin_rules_ok: triBool(src.admin_rules_ok),
    rules_summary: linesText(src.rules_summary),
    level: ufwLevel(src)
  };
}

function fail2banLevel(source) {
  var installed = source.installed === true;
  var privileged = source.privileged_read === true;
  if (!installed ||
      source.service_active === false ||
      source.kit_jail_present === false ||
      source.action_configured === false) {
    return 'critical';
  }
  if (privileged && (source.jail_active === false || source.actions_ok === false)) return 'critical';
  if (!privileged) return 'warning';
  return 'ok';
}

function normalizeFail2ban(source) {
  var src = isPlainObject(source) ? source : {};
  return {
    privileged_read: src.privileged_read === true,
    installed: src.installed === true,
    service_active: triBool(src.service_active),
    kit_jail_present: triBool(src.kit_jail_present),
    action_configured: triBool(src.action_configured),
    jail_active: triBool(src.jail_active),
    actions_ok: triBool(src.actions_ok),
    currently_banned: toNonNegInt(src.currently_banned),
    total_banned: toNonNegInt(src.total_banned),
    banned_ips: stringArray(src.banned_ips),
    recent_log: linesText(src.recent_log),
    level: fail2banLevel(src)
  };
}

function hostLevel(status) {
  if (status === 'fail') return 'critical';
  if (status === 'warn') return 'warning';
  return 'ok';
}

function normalizeHostChecks(rawChecks) {
  var out = [];
  var i;
  var check;
  var status;
  if (!Array.isArray(rawChecks)) return out;
  for (i = 0; i < rawChecks.length; i++) {
    check = rawChecks[i];
    if (!isPlainObject(check)) continue;
    status = asString(check.status);
    if (!HOST_STATUSES[status]) status = 'warn';
    out.push({
      id: asString(check.id),
      label: asString(check.label),
      status: status,
      level: hostLevel(status),
      detail: asString(check.detail).trim(),
      repairable: check.repairable === true
    });
  }
  return out;
}

function normalizeHealthSnapshot(rawSnapshot, privilegedOverlay) {
  var source = isPlainObject(rawSnapshot) ? rawSnapshot : {};
  return {
    containers: normalizeContainers(source.containers),
    security: {
      ufw: normalizeUfw(selectSecurityBlock(source, privilegedOverlay, 'ufw')),
      fail2ban: normalizeFail2ban(selectSecurityBlock(source, privilegedOverlay, 'fail2ban'))
    },
    host_checks: normalizeHostChecks(source.host_checks)
  };
}

function joinList(items) {
  if (items.length === 0) return '';
  if (items.length === 1) return items[0];
  if (items.length === 2) return items[0] + ' and ' + items[1];
  var out = items[0];
  var i;
  for (i = 1; i < items.length - 1; i++) out += ', ' + items[i];
  return out + ', and ' + items[items.length - 1];
}

function raiseLevel(current, level) {
  if (level === 'critical') return 'critical';
  if (level === 'warning' && current !== 'critical') return 'warning';
  return current;
}

function ufwRealIssue(ufw) {
  if (!isPlainObject(ufw) || !hasOwn(ufw, 'installed')) return false;
  if (ufw.installed !== true) return true;
  if (ufw.privileged_read === true && (ufw.active !== true || ufw.app_ports_ok === false)) return true;
  if (ufw.admin_rules_ok === false) return true;
  return false;
}

function fail2banFailure(fail2ban) {
  if (!isPlainObject(fail2ban) || !hasOwn(fail2ban, 'installed')) return false;
  if (fail2ban.installed !== true) return true;
  if (fail2ban.service_active === false ||
      fail2ban.kit_jail_present === false ||
      fail2ban.action_configured === false) {
    return true;
  }
  if (fail2ban.privileged_read === true &&
      (fail2ban.jail_active === false || fail2ban.actions_ok === false)) {
    return true;
  }
  return false;
}

function securityInFailingList(block, realIssue) {
  if (!isPlainObject(block)) return false;
  if (block.level === 'critical') return true;
  return block.level === 'warning' && realIssue;
}

function deriveHealthAlerts(normalizedSnapshot) {
  var source = isPlainObject(normalizedSnapshot) ? normalizedSnapshot : {};
  var containers = Array.isArray(source.containers) ? source.containers : [];
  var checks = Array.isArray(source.host_checks) ? source.host_checks : [];
  var security = isPlainObject(source.security) ? source.security : {};
  var ufw = isPlainObject(security.ufw) ? security.ufw : {};
  var fail2ban = isPlainObject(security.fail2ban) ? security.fail2ban : {};
  var overallLevel = 'ok';
  var unhealthyContainers = [];
  var warningContainers = [];
  var failingHostChecks = [];
  var needsStackRestart = false;
  var needsHostRepair = false;
  var ufwIssue = ufwRealIssue(ufw);
  var fail2banIssue = fail2banFailure(fail2ban);
  var sentences = [];
  var containerBits = [];
  var actions = [];
  var bannerMessage = '';
  var i;
  var container;
  var check;

  for (i = 0; i < containers.length; i++) {
    container = containers[i];
    if (!isPlainObject(container)) continue;
    overallLevel = raiseLevel(overallLevel, container.level);
    if (container.level === 'critical') unhealthyContainers.push(asString(container.name));
    else if (container.level === 'warning') warningContainers.push(asString(container.name));
    if (container.level !== 'stopped' &&
        (container.level === 'critical' || container.quadlet_drift === true || container.health_status === 'unhealthy')) {
      needsStackRestart = true;
    }
  }

  for (i = 0; i < checks.length; i++) {
    check = checks[i];
    if (!isPlainObject(check)) continue;
    overallLevel = raiseLevel(overallLevel, check.level);
    if (check.status === 'fail' || check.status === 'warn') failingHostChecks.push(asString(check.label));
    if (check.repairable === true && check.status !== 'ok') needsHostRepair = true;
  }

  overallLevel = raiseLevel(overallLevel, ufw.level);
  overallLevel = raiseLevel(overallLevel, fail2ban.level);
  if (securityInFailingList(ufw, ufwIssue)) failingHostChecks.push('ufw');
  if (securityInFailingList(fail2ban, fail2banIssue)) failingHostChecks.push('fail2ban');
  if (ufwIssue || fail2banIssue) needsHostRepair = true;

  if (unhealthyContainers.length > 0) {
    containerBits.push(joinList(unhealthyContainers) + (unhealthyContainers.length === 1 ? ' is unhealthy' : ' are unhealthy'));
  }
  if (warningContainers.length > 0) {
    containerBits.push(joinList(warningContainers) + (warningContainers.length === 1 ? ' needs attention' : ' need attention'));
  }
  if (containerBits.length > 0) sentences.push(containerBits.join(', ') + '.');
  if (ufw.level === 'warning' && !ufwIssue) sentences.push('UFW status is unknown without administrative access.');
  if (fail2ban.level === 'warning' && !fail2banIssue) sentences.push('Fail2ban status is unknown without administrative access.');
  if (failingHostChecks.length > 0) sentences.push('Host checks need attention: ' + joinList(failingHostChecks) + '.');
  if (needsStackRestart) actions.push('"' + STACK_RESTART_ACTION + '"');
  if (needsHostRepair) actions.push('"' + HOST_REPAIR_ACTION + '"');
  if (actions.length === 1) sentences.push('Use ' + actions[0] + ' to fix.');
  else if (actions.length > 1) sentences.push('Use ' + actions.join(' and ') + ' to fix.');
  if (overallLevel !== 'ok' && sentences.length === 0) sentences.push('Health status needs attention.');
  if (overallLevel !== 'ok') bannerMessage = sentences.join(' ');

  return {
    overallLevel: overallLevel,
    unhealthyContainers: unhealthyContainers,
    warningContainers: warningContainers,
    failingHostChecks: failingHostChecks,
    needsStackRestart: needsStackRestart,
    needsHostRepair: needsHostRepair,
    bannerMessage: bannerMessage
  };
}

function indexSecrets(secrets) {
  var byId = {};
  var byKey = {};
  var i;
  var secret;
  var id;
  var key;
  if (!Array.isArray(secrets)) return { byId: byId, byKey: byKey };
  for (i = 0; i < secrets.length; i++) {
    secret = secrets[i];
    if (!isPlainObject(secret)) continue;
    id = asString(secret.id);
    key = asString(secret.key);
    if (id !== '' && !hasOwn(byId, id)) byId[id] = secret;
    if (key !== '' && !hasOwn(byKey, key)) byKey[key] = secret;
  }
  return { byId: byId, byKey: byKey };
}

function secretValue(secret) {
  if (!isPlainObject(secret) || secret.value == null) return '';
  return String(secret.value);
}

function normalizeSecretsPayload(rawSecretsResponse) {
  var unlocked = !!(rawSecretsResponse && rawSecretsResponse.status === 'ok');
  var index = unlocked ? indexSecrets(rawSecretsResponse.secrets) : { byId: {}, byKey: {} };
  var items = [];
  var i;
  var entry;
  var secret;
  var value;
  for (i = 0; i < CREDENTIALS_CATALOG.length; i++) {
    entry = CREDENTIALS_CATALOG[i];
    secret = null;
    value = '';
    if (unlocked) {
      if (hasOwn(index.byId, entry.id)) secret = index.byId[entry.id];
      else if (hasOwn(index.byKey, entry.key)) secret = index.byKey[entry.key];
      value = secretValue(secret);
    }
    items.push({
      id: entry.id,
      container: entry.container,
      container_label: entry.container_label,
      key: entry.key,
      account: secret && asString(secret.account).trim() !== '' ? asString(secret.account).trim() : entry.account,
      purpose: entry.purpose,
      value: value,
      hasValue: value !== ''
    });
  }
  return { unlocked: unlocked, items: items };
}

if (typeof window !== 'undefined') {
  window.CONTAINER_HEALTH_CATALOG = CONTAINER_HEALTH_CATALOG;
  window.CREDENTIALS_CATALOG = CREDENTIALS_CATALOG;
  window.normalizeHealthSnapshot = normalizeHealthSnapshot;
  window.deriveHealthAlerts = deriveHealthAlerts;
  window.normalizeSecretsPayload = normalizeSecretsPayload;
}

if (typeof module !== 'undefined' && module.exports) {
  module.exports = {
    CONTAINER_HEALTH_CATALOG: CONTAINER_HEALTH_CATALOG,
    CREDENTIALS_CATALOG: CREDENTIALS_CATALOG,
    normalizeHealthSnapshot: normalizeHealthSnapshot,
    deriveHealthAlerts: deriveHealthAlerts,
    normalizeSecretsPayload: normalizeSecretsPayload
  };
}
