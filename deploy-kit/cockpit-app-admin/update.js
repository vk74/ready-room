/* Version: 0.28.16
 * Purpose: Main logic for the Cockpit updates panel.
 * Handles check for updates (list releases), download of the selected release, delete of the staged kit,
 * the pre-update instance check, and install of the staged kit (detached + polling).
 * Communicates with host scripts via update-dispatch.sh using cockpit.spawn().
 * Install, download, delete, re-check, and primary-action flags come from updatePanelActions in helper.update.status.js.
 * A staged kit whose agreements still need acceptance opens the agreements dialog before the sudo dialog.
 * State machine: IDLE | INSTALLING | FINISHED_SUCCESS | FINISHED_FAILED.
 * On init, calls update-progress first to reconnect to an in-progress update if any.
 * Cockpit package; filename: update.js
 *
 * Changes in v0.28.16:
 * - Start update opens the agreements dialog before sudo when agreementsGate.needsAcceptance is true. Cancel or Escape stays on the current version.
 * - Accept and continue stores the chosen locale and then opens the sudo dialog. start-update receives --accept-agreements with that locale.
 * - The updates section notice and the sudo confirmation line follow the staged agreements gate.
 *
 * Changes in v0.28.13:
 * - A closed instance gate shows the updates-disabled notice, disables the beta checkbox, and turns off check, download, install, and re-check through updatePanelActions.
 *
 * Changes in v0.28.8:
 * - refreshUI marks exactly one of Check, Download, and Start update as primary from primaryAction.
 * - The delete button stays in the Downloaded cell, stays visible while a kit is staged (disabled when busy), and uses deleteLabel, deleteTitle, and aria-label.
 *
 * Changes in v0.28.7:
 * - When pre-update verification reports master-schema discrepancies, prints a clear warning in `#output` (and in the precheck summary) stating that upgrades are only supported for unmodified databases matching the standard master schema.
 * - Checking `Enable beta versions` (`#chk-beta`) opens `#beta-modal` warning that beta versions are not recommended for production installations before saving `set-include-beta true`.
 *
 * Changes in v0.28.6:
 * - Copy output copies the update log via the clipboard API, with a textarea fallback, and shows Copied or Copy failed for 1.5 seconds.
 *
 * Changes in v0.28.5:
 * - Renders the pre-update instance check and runs verify-instance from Re-check instance.
 * - A staged kit with blockers cannot open the sudo modal. Warnings require the acknowledgement checkbox and pass --ack-warnings to start-update.
 * - The status badge reads check failed (blockers), ready (with warnings), or ready to install.
 *
 * Changes in v0.28.3:
 * - Removed GitHub access key status and save handlers (`github-token-status`, `set-github-token`).
 *
 * Changes in v0.26.3:
 * - Install progress and output stay in the panel. Removed the full-screen overlay and Dismiss button.
 * - Download, delete, check, install, and Clear stay available after a finished install and reset that finished state.
 * - After a finished install, the status badge follows a staged kit or a releases list when one is present.
 * - Install is one start-update process. The sudo password is sent on its stdin and cleared from memory.
 * - Update output highlights phase headings, banners, rules, and status markers.
 * - Version card shows installed on and last updated. Last checked uses the same timestamp formatting.
 * - The check button label and enabled state come from updatePanelActions. There is no separate refresh button.
 * - Checking for updates also re-reads the GitHub access key status.
 *
 * Changes in v0.26.2:
 * - Dispatch path is /usr/local/share/cockpit/app-admin/update-dispatch.sh.
 *
 * Changes in v0.25.5:
 * - Strip ANSI escape codes from overlay output chunks during progress polling.
 * - Populate Output from update-progress logContent when reconnecting to a finished update on init.
 *
 * Changes in v0.25.4:
 * - Install reads the start-update result from the spawn stream. Cockpit delivers
 *   that output only to the stream callback, so the promise body is empty and was
 *   shown as "Failed to start update: status idle" while apply-update.sh was running.
 * - The Output panel receives the same apply-update log as the progress overlay.
 *
 * Changes in v0.25.2:
 * - Latest available uses the same unknown-to-em-dash formatting as the installed version.
 * - Download, install, and delete stay in sync with panelActions during install and finished states.
 *   The status badge and fallback notes are left unchanged while an install is in progress or just finished.
 * - Fallback notes stay hidden when the installation is up to date, and when nothing newer is available and no kit is staged.
 * - Check for updates and Refresh updates list are disabled while an operation is running or an install is in progress.
 * - A successful install clears the releases list and fallback notes before status is re-read.
 * - Cockpit panel install completion re-reads system status.
 * - Refresh updates list, opening Updates, and window focus / tab visibility re-read system status and the GitHub key status.
 *   Focus and visibility refresh only while Updates is visible, no operation is running, and an install is not in progress.
 *
 * Changes in v0.24.5:
 * - Version card shows the staged kit under Downloaded. Refresh re-reads local status.
 * - Delete download asks for confirmation, then discard-download, and does not clear the releases list.
 * - Install, download, and delete follow updatePanelActions. Install uses the staged kit, not the selected release.
 * - Install reads status before the sudo modal and passes that staged version to start-update.
 * - A start-update result other than started or already_running is shown as an error, and the Cockpit panel install is not started.
 * - Beta checkbox persists include-beta and reloads status. It no longer clears latest or downloaded in memory.
 * - Opening Updates re-reads status without clearing the releases list.
 * - With no releases list, updates.json notes show only when the staged kit is empty or matches latest.
 * - Status badge follows the staged kit: a downloaded kit is ready to install even when the last check found nothing newer.
 *
 * Changes in v0.23.10:
 * - Consumes .accent-* / .inset-table catalog (was .evi-*).
 *
 * Changes in v0.23.5:
 * - github-token-status / set-github-token via dispatch; badge and save flow.
 * - Token is sent on stdin and never stored on state or written to the output panel.
 * - Check for updates is not gated on whether a key is saved.
 * - Save parses the last JSON object from spawn output (Cockpit err:out).
 *
 * Changes in v0.21.8:
 * - onReleaseSelected/autoSelectRecommended now call showReleaseNotes() with the
 *   selected/recommended release's releaseNotes (list-releases.sh now returns this
 *   field per-release) so notes are visible before the user downloads/installs.
 * - showReleaseNotes(): shows a "no additional notes for this release" placeholder
 *   instead of hiding the box when notes are empty (dev left --note blank).
 *
 * Changes in v1.4.4:
 * - ensureUpdateDialogPortaled: move overlay/sudo modal to document.body (avoids overflow clipping)
 * - launchBothProcesses: show progress overlay when update starts
 * - installUpdate: reset FINISHED_* UI state so retry after failed update works
 *
 * Changes in v1.4.3:
 * - formatInstalledVersion: hide placeholder "unknown" in INSTALLED VERSION card (show em dash)
 *
 * Changes in v1.4.2:
 * - DISPATCH_PATH updated to /usr/local/share/cockpit/evi-admin/evi-update-dispatch.sh
 *   (update panel is now embedded inside evi-admin; dispatch script lives alongside admin).
 *
 * Changes in v1.4.1:
 * - sudo modal now includes install description (replaces old window.confirm confirmation step)
 * - showSudoModal() populates version label in modal title
 * - Modal button renamed from "Verify & Install" to "Install"
 * - Added sudo-modal-version span, sudo-what list, sudo-note paragraph to modal HTML
 *
 * Changes in v1.4.0:
 * - installUpdate() now shows sudo password modal instead of launching start-update directly
 * - New: showSudoModal(), hideSudoModal(), verifySudoAndInstall(), launchBothProcesses()
 * - Cockpit panel install runs as a separate detached process (start-cockpit-install dispatch)
 * - New: pollCockpitInstall(), updateCockpitInstallStatus() — polls cockpit-install-progress
 * - showFinishedState() shows both container update result and cockpit install result
 * - state extended: sudoPassword, cockpitInstallState, cockpitInstallExitCode, cockpitLogOffset
 *
 * Changes in v1.3.0:
 * - checkForUpdates now calls list-releases dispatch and populates a selectable releases list panel
 * - New renderReleasesList(), autoSelectRecommended(), onReleaseSelected(), findRelease()
 * - downloadUpdate passes --version <selectedVersion> to dispatch
 * - refreshUI handles both list-based and single-version (persisted) state
 * - Beta checkbox change clears releases list and selected version
 *
 * Changes in v1.2.1:
 * - Beta checkbox change handler: reset stale update state (available/downloaded/latestVersion)
 *   and call refreshUI() so Download/Install are disabled until user re-checks with new preference
 *
 * Changes in v1.2.0:
 * - Removed superuser:'try' from start-update spawn (rootless podman requires user context)
 * - Beta checkbox: reads includeBeta from updates.json, sends --include-prerelease to check-updates
 * - Persist beta preference via set-include-beta dispatch command
 *
 * Changes in v1.1.0:
 * - Install uses start-update (detached) + update-progress polling; reconnectable UI
 * - State machine: IDLE, INSTALLING, FINISHED_SUCCESS, FINISHED_FAILED
 * - init() calls update-progress before read-status to detect running update
 * - Compatibility check: disable install when compatible === false
 * - Dismiss button calls cleanup-update and returns to IDLE
 *
 * Changes in v1.0.1:
 * - Strip ANSI escape codes in appendOutput(); loadStatus() in runOperation catch
 */

(function () {
  'use strict';

  /* =====================================================================
   * Theme sync — inherit Cockpit shell dark/light theme
   * ===================================================================== */

  function isDarkColor(colorStr) {
    if (!colorStr) return false;
    var m = colorStr.match(/rgba?\(\s*(\d+)\s*,\s*(\d+)\s*,\s*(\d+)/);
    if (!m) return false;
    var r = parseInt(m[1], 10) / 255;
    var g = parseInt(m[2], 10) / 255;
    var b = parseInt(m[3], 10) / 255;
    var lum = 0.2126 * r + 0.7152 * g + 0.0722 * b;
    return lum < 0.4;
  }

  function applyTheme() {
    try {
      var parentBody = window.parent.document.body;
      if (!parentBody) return;
      var bg = window.parent.getComputedStyle(parentBody).backgroundColor;
      document.documentElement.classList.toggle('theme-dark', isDarkColor(bg));
    } catch (e) {
      /* parent not accessible */
    }
  }

  function syncTheme() {
    requestAnimationFrame(function () {
      applyTheme();
    });
  }

  applyTheme();

  try {
    var parentDoc = window.parent.document;
    var themeObs = new MutationObserver(syncTheme);
    themeObs.observe(parentDoc.documentElement, { attributes: true, attributeFilter: ['class', 'style'] });
    themeObs.observe(parentDoc.body, { attributes: true, attributeFilter: ['class', 'style'] });
  } catch (e) {
    /* parent not accessible */
  }

  /* =====================================================================
   * Constants
   * ===================================================================== */

  var DISPATCH_PATH = '/usr/local/share/cockpit/app-admin/update-dispatch.sh';
  var POLL_INTERVAL_MS = 2000;

  // Precheck codes that mean the live database does not match the reference
  // master schema. An upgrade is supported only when none of these are present.
  var SCHEMA_DRIFT_CODES = {
    schema_version_mismatch: true,
    baseline_manifest_missing: true,
    missing_schema_object: true,
    modified_schema_object: true,
    modified_function_or_trigger: true,
    extra_schema_object: true,
    target_collision: true,
    missing_or_tampered_system_key: true
  };

  /* =====================================================================
   * DOM references
   * ===================================================================== */

  var els = {};

  /* =====================================================================
   * State
   * ===================================================================== */

  var state = {
    uiState: 'IDLE',           // IDLE | INSTALLING | FINISHED_SUCCESS | FINISHED_FAILED
    operationRunning: false,
    currentProcess: null,
    updateData: null,          // from updates.json (persisted state)
    pollTimer: null,
    logOffset: 0,
    installExitCode: null,
    includeBeta: false,
    releasesList: [],          // array of release objects from list-releases
    selectedVersion: null,     // version string selected by user in the list
    confirmedInstallVersion: '', // staged version shown in the sudo modal for this install
    sudoPassword: null,        // held in memory only until start-update reads it
    acceptedAgreementsLocale: null, // locale passed to start-update after the agreements dialog
    agreementReviewLocale: 'en',
    pendingAgreementsGate: null,
    agreementDocuments: { license: {}, service: {} }
  };

  var outputRawText = '';
  var copyOutputTimer = null;
  var copyFeedbackGen = 0;

  /* =====================================================================
   * Update status display — read updates.json and refresh UI
   * ===================================================================== */

  function loadStatus() {
    var proc = cockpit.spawn([DISPATCH_PATH, 'read-status'], {
      err: 'out'
    });

    proc.then(function (data) {
      try {
        state.updateData = JSON.parse(data);
        state.includeBeta = !!(state.updateData && state.updateData.includeBeta === true);
        if (els.chkBeta) {
          els.chkBeta.checked = state.includeBeta;
        }
      } catch (e) {
        state.updateData = null;
      }
      refreshUI();
    });

    proc.catch(function () {
      state.updateData = null;
      refreshUI();
    });
  }

  function formatInstalledVersion(version) {
    if (!version || version === 'unknown') {
      return '—';
    }
    return version;
  }

  function formatDownloadedVersion(version) {
    if (!version) {
      return '—';
    }
    return version;
  }

  function panelActions() {
    var d = state.updateData;
    var hasList = !!(state.releasesList && state.releasesList.length > 0);
    var selectedRelease = state.selectedVersion ? findRelease(state.selectedVersion) : null;
    return updatePanelActions({
      stagedVersion: d && d.stagedVersion,
      latestVersion: d && d.latestVersion,
      stagedCompatible: d ? d.compatible : true,
      selectedVersion: state.selectedVersion,
      selectedCompatible: selectedRelease ? selectedRelease.compatible : true,
      hasList: hasList,
      busy: state.operationRunning === true
        || state.uiState === 'INSTALLING',
      precheckStatus: (d && d.precheck && typeof d.precheck.status === 'string') ? d.precheck.status : '',
      updatesAllowed: d ? d.updatesAllowed !== false : true,
      agreementsNeedsAcceptance: !!(d && d.agreementsGate && d.agreementsGate.needsAcceptance === true)
    });
  }

  function formatTimestamp(ts) {
    if (!ts) return '—';
    try {
      var d = new Date(ts);
      if (isNaN(d.getTime())) return ts;
      return d.toLocaleString();
    } catch (e) {
      return ts;
    }
  }

  // Marks one action button as the primary next step and the others as secondary.
  function setActionButtonVariant(btn, isPrimary) {
    if (!btn) return;
    btn.classList.toggle('update-btn-primary', isPrimary);
    btn.classList.toggle('update-btn-secondary', !isPrimary);
  }

  function refreshUI() {
    var d = state.updateData;
    var hasList = !!(state.releasesList && state.releasesList.length > 0);

    /* --- Version card --- */
    if (!d) {
      els.currentVersion.textContent = '—';
      if (els.downloadedVersion) els.downloadedVersion.textContent = '—';
      els.latestVersion.textContent = '—';
    } else {
      els.currentVersion.textContent = formatInstalledVersion(d.currentVersion);
      if (els.downloadedVersion) {
        els.downloadedVersion.textContent = formatDownloadedVersion(d.stagedVersion);
      }
      els.latestVersion.textContent = formatInstalledVersion(d.latestVersion);
    }
    if (els.installedDate) els.installedDate.textContent = formatTimestamp(d && d.deployedAt);
    if (els.lastUpdatedDate) els.lastUpdatedDate.textContent = formatTimestamp(d && d.lastUpdatedAt);
    els.lastCheck.textContent = d && d.lastCheck ? formatTimestamp(d.lastCheck) : 'never';

    /* Version numbers stay live during install. Keep the installing or finished badge
       only while installing, or after finish when there is no staged kit and no releases list. */
    var actions = panelActions();
    renderPrecheckReport(d, actions);
    var stagedVersion = (d && typeof d.stagedVersion === 'string') ? d.stagedVersion : '';
    var finishedState = state.uiState === 'FINISHED_SUCCESS' || state.uiState === 'FINISHED_FAILED';
    var inInstallFlow = state.uiState === 'INSTALLING'
      || (finishedState && !hasList && !stagedVersion);

    if (!inInstallFlow) {
      var isUpToDate = !!(d && d.currentVersion && d.latestVersion
        && d.currentVersion !== 'unknown'
        && d.currentVersion === d.latestVersion);

      if (stagedVersion && d.compatible === false) {
        setBadge('warning', 'update available');
        setCompatibilityWarning(true);
      } else if (stagedVersion) {
        if (d.precheck && d.precheck.status === 'blockers') {
          setBadge('warning', 'check failed (blockers)');
        } else if (d.precheck && d.precheck.status === 'warnings') {
          setBadge('info', 'ready (with warnings)');
        } else {
          setBadge('info', 'ready to install');
        }
        setCompatibilityWarning(false);
      } else if (hasList) {
        setBadge('warning', state.releasesList.length + ' update(s) available');
        setCompatibilityWarning(false);
      } else if (d && d.available && !isUpToDate) {
        setBadge('warning', 'update available');
        setCompatibilityWarning(false);
      } else if (d) {
        setBadge('success', 'up to date');
        setCompatibilityWarning(false);
      } else {
        setBadge('neutral', 'unknown');
        setCompatibilityWarning(false);
      }

      if (!hasList) {
        if (actions.showFallbackNotes && d && ((d.available && !isUpToDate) || stagedVersion)) {
          showReleaseNotes(d.releaseNotes);
        } else {
          hideReleaseNotes();
        }
      }
    }

    setActionButtonVariant(els.btnCheck, actions.primaryAction === 'check');
    setActionButtonVariant(els.btnDownload, actions.primaryAction === 'download');
    setActionButtonVariant(els.btnInstall, actions.primaryAction === 'install');

    els.btnDownload.disabled = !actions.downloadEnabled;
    els.btnInstall.disabled = !actions.installEnabled;
    els.btnInstall.textContent = actions.installLabel;
    if (els.btnDeleteDownload) {
      els.btnDeleteDownload.classList.toggle('hidden', !actions.deleteVisible);
      els.btnDeleteDownload.disabled = !actions.deleteEnabled;
      els.btnDeleteDownload.textContent = actions.deleteLabel;
      els.btnDeleteDownload.title = actions.deleteTitle;
      els.btnDeleteDownload.setAttribute('aria-label', actions.deleteTitle);
    }

    els.btnCheck.disabled = !actions.checkEnabled;
    els.btnCheck.textContent = actions.checkLabel;
    if (els.updatesGatedWarning) {
      els.updatesGatedWarning.classList.toggle('hidden', !(d && d.updatesAllowed === false));
    }
    if (els.agreementsPendingNotice) {
      els.agreementsPendingNotice.classList.toggle('hidden', !actions.requiresAgreementAcceptance);
    }
    if (els.chkBeta) {
      els.chkBeta.disabled = !!(d && d.updatesAllowed === false);
    }
  }

  // Returns precheck items whose code is a master-schema drift finding.
  // Items with any other code, or with no code, are left out.
  function getSchemaDriftItems(precheck) {
    var items = (precheck && Array.isArray(precheck.items)) ? precheck.items : [];
    var drift = [];
    var i;
    for (i = 0; i < items.length; i++) {
      var item = items[i];
      if (item && item.code && SCHEMA_DRIFT_CODES[item.code] === true) {
        drift.push(item);
      }
    }
    return drift;
  }

  // Uses the report's count field when it is a number; otherwise counts items
  // of that severity. The summary must not print "undefined".
  function precheckSeverityTotal(precheck, countKey, severity) {
    if (precheck && typeof precheck[countKey] === 'number') {
      return precheck[countKey];
    }
    var items = (precheck && Array.isArray(precheck.items)) ? precheck.items : [];
    var total = 0;
    var i;
    for (i = 0; i < items.length; i++) {
      if (items[i] && items[i].severity === severity) total++;
    }
    return total;
  }

  // Appends the master-schema warning to #output once. A later render of the
  // same text is a no-op so refresh and re-check do not duplicate the notice.
  function ensureSchemaDriftOutputNotice(precheck) {
    var driftItems = getSchemaDriftItems(precheck);
    if (driftItems.length === 0) return;
    if (els.output && els.output.textContent.indexOf('Upgrades are only supported for unmodified databases') !== -1) return;
    if (els.outputWrapper) els.outputWrapper.classList.remove('hidden');
    var lines = [
      '',
      ' [✗] Database schema differs from the reference master schema.',
      '     Upgrades are only supported for unmodified databases that match the standard master schema.',
      '     Discrepancies with the master schema:'
    ];
    driftItems.forEach(function (item) {
      var sev = item.severity || 'BLOCKER';
      var code = item.code ? ' (' + item.code + ')' : '';
      var obj = item.object ? ' ' + item.object + ':' : '';
      var msg = item.message || '';
      lines.push('      - [' + sev + ']' + code + obj + ' ' + msg);
    });
    lines.push('     Restore the database schema to the standard state and click Re-check instance before updating.');
    lines.push('');
    appendOutput(lines.join('\n'));
  }

  function renderPrecheckReport(d, actions) {
    if (!els.precheckWrapper) return;
    if (!(d && d.stagedVersion && d.precheck && typeof d.precheck === 'object')) {
      els.precheckWrapper.classList.add('hidden');
      if (els.precheckList) {
        els.precheckList.innerHTML = '';
        els.precheckList.classList.add('hidden');
      }
      return;
    }

    els.precheckWrapper.classList.remove('hidden');
    if (els.btnRecheck) {
      els.btnRecheck.disabled = !(actions && actions.recheckEnabled);
    }

    var status = (typeof d.precheck.status === 'string') ? d.precheck.status : '';
    if (els.precheckBadge) {
      var badgeType = 'neutral';
      var badgeText = status || 'unknown';
      if (status === 'clean') {
        badgeType = 'success';
        badgeText = 'clean';
      } else if (status === 'warnings') {
        badgeType = 'warning';
        badgeText = 'warnings';
      } else if (status === 'blockers') {
        badgeType = 'warning';
        badgeText = 'blockers';
      }
      els.precheckBadge.textContent = badgeText;
      els.precheckBadge.className = 'update-badge update-badge-' + badgeType;
    }
    if (els.precheckSummary) {
      if (status === 'clean') {
        els.precheckSummary.textContent = 'This instance matches the expected catalog and configuration.';
      } else if (status === 'warnings') {
        els.precheckSummary.textContent = 'Instance drift was found. Review the warnings and acknowledge them before starting the update.';
      } else if (status === 'blockers') {
        var p = d.precheck;
        var driftItems = (p && p.status === 'blockers') ? getSchemaDriftItems(p) : [];
        if (driftItems.length > 0) {
          var blockers = precheckSeverityTotal(p, 'blockersCount', 'BLOCKER');
          var warnings = precheckSeverityTotal(p, 'warningsCount', 'WARNING');
          els.precheckSummary.textContent = 'Blocking issues were found (' + blockers + ' blocker(s)'
            + (warnings > 0 ? ', ' + warnings + ' warning(s)' : '')
            + '). Database schema differs from the reference master schema — upgrades are only supported for unmodified databases. Restore the database schema to the standard state and click Re-check instance.';
          ensureSchemaDriftOutputNotice(p);
        } else {
          els.precheckSummary.textContent = 'Blocking issues must be resolved before the update can start. Fix them, then click Re-check instance.';
        }
      } else {
        els.precheckSummary.textContent = '';
      }
    }

    if (!els.precheckList) return;
    var items = d.precheck.items;
    if (!Array.isArray(items) || items.length === 0) {
      els.precheckList.innerHTML = '';
      els.precheckList.classList.add('hidden');
      return;
    }

    var html = '';
    var i;
    for (i = 0; i < items.length; i++) {
      var item = items[i] || {};
      var severity = (typeof item.severity === 'string') ? item.severity : '';
      var label = '[WARNING]';
      var itemClass = 'update-precheck-item update-precheck-item-warning';
      if (severity === 'BLOCKER') {
        label = '[BLOCKER]';
        itemClass = 'update-precheck-item update-precheck-item-blocker';
      } else if (severity !== 'WARNING') {
        label = '[' + severity + ']';
        itemClass = 'update-precheck-item';
      }
      var objectText = (typeof item.object === 'string') ? item.object : '';
      var messageText = (typeof item.message === 'string') ? item.message : '';
      html += '<div class="' + itemClass + '">'
        + escapeHtml(label) + ' '
        + escapeHtml(objectText) + ' '
        + escapeHtml(messageText)
        + '</div>';
    }
    els.precheckList.innerHTML = html;
    els.precheckList.classList.remove('hidden');
  }

  function setBadge(type, text) {
    els.statusBadge.textContent = text;
    els.statusBadge.className = 'update-badge update-badge-' + type;
  }

  function setCompatibilityWarning(show) {
    if (!els.compatibilityWarning) return;
    if (show) {
      els.compatibilityWarning.classList.remove('hidden');
    } else {
      els.compatibilityWarning.classList.add('hidden');
    }
  }

  function showReleaseNotes(notes) {
    if (!els.releaseNotesWrapper || !els.releaseNotes) return;
    if (!notes || notes === '...') {
      els.releaseNotes.textContent = 'No additional notes for this release.';
      els.releaseNotesWrapper.classList.remove('hidden');
      return;
    }
    var decoded = notes.replace(/\\n/g, '\n');
    els.releaseNotes.textContent = decoded;
    els.releaseNotesWrapper.classList.remove('hidden');
  }

  function hideReleaseNotes() {
    els.releaseNotesWrapper.classList.add('hidden');
    els.releaseNotes.textContent = '';
  }

  /* =====================================================================
   * Releases list — render, select, auto-recommend
   * ===================================================================== */

  function findRelease(version) {
    if (!state.releasesList) return null;
    for (var i = 0; i < state.releasesList.length; i++) {
      if (state.releasesList[i].version === version) return state.releasesList[i];
    }
    return null;
  }

  function renderReleasesList() {
    var list = state.releasesList;
    if (!list || list.length === 0) {
      hideReleasesList();
      return;
    }

    var recommendedVersion = findRecommendedVersion();

    var html = '';
    for (var i = 0; i < list.length; i++) {
      var rel = list[i];
      var classes = 'update-release-item';
      if (!rel.compatible) classes += ' incompatible';
      if (rel.version === recommendedVersion) classes += ' recommended';

      var compatBadge = '';
      if (rel.compatible) {
        compatBadge = '<span class="update-release-badge update-release-badge-ok">compatible</span>';
      } else {
        var reqLabel = rel.minVersion ? 'requires ' + escapeHtml(rel.minVersion) : 'incompatible';
        compatBadge = '<span class="update-release-badge update-release-badge-warn">' + reqLabel + '</span>';
      }

      var extraBadges = '';
      if (rel.prerelease) {
        extraBadges += ' <span class="update-release-badge update-release-badge-beta">beta</span>';
      }
      if (rel.version === recommendedVersion) {
        extraBadges += ' <span class="update-release-badge update-release-badge-recommended">recommended</span>';
      }

      html += '<label class="' + classes + '">'
        + '<input type="radio" name="release-version" value="' + escapeHtml(rel.version) + '"'
        + ' class="update-release-radio"'
        + (rel.compatible ? '' : ' disabled')
        + '>'
        + '<span class="update-release-version">' + escapeHtml(rel.version) + '</span>'
        + '<span class="update-release-min">min: ' + escapeHtml(rel.minVersion || '—') + '</span>'
        + compatBadge
        + extraBadges
        + '</label>';
    }

    els.releasesList.innerHTML = html;
    els.releasesWrapper.classList.remove('hidden');

    var radios = els.releasesList.querySelectorAll('input[name="release-version"]');
    for (var j = 0; j < radios.length; j++) {
      radios[j].addEventListener('change', onReleaseSelected);
    }
  }

  function findRecommendedVersion() {
    var list = state.releasesList;
    if (!list || list.length === 0) return null;
    for (var i = 0; i < list.length; i++) {
      if (list[i].compatible) return list[i].version;
    }
    return null;
  }

  function autoSelectRecommended() {
    var recommended = findRecommendedVersion();
    if (!recommended) return;

    state.selectedVersion = recommended;

    var radio = els.releasesList.querySelector('input[value="' + recommended + '"]');
    if (radio) {
      radio.checked = true;
      var item = radio.closest('.update-release-item');
      if (item) item.classList.add('selected');
    }

    var rel = findRelease(recommended);
    showReleaseNotes(rel ? rel.releaseNotes : '');

    refreshUI();
  }

  function onReleaseSelected(e) {
    state.selectedVersion = e.target.value;

    var items = els.releasesList.querySelectorAll('.update-release-item');
    for (var i = 0; i < items.length; i++) {
      items[i].classList.remove('selected');
    }
    var item = e.target.closest('.update-release-item');
    if (item) item.classList.add('selected');

    var rel = findRelease(state.selectedVersion);
    showReleaseNotes(rel ? rel.releaseNotes : '');
    refreshUI();
  }

  function hideReleasesList() {
    if (els.releasesWrapper) {
      els.releasesWrapper.classList.add('hidden');
    }
    if (els.releasesList) {
      els.releasesList.innerHTML = '';
    }
  }

  function escapeHtml(str) {
    if (!str) return '';
    return str.replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;').replace(/"/g, '&quot;');
  }

  /* =====================================================================
   * Polling for update progress (detached install)
   * ===================================================================== */

  function stopPolling() {
    if (state.pollTimer) {
      clearTimeout(state.pollTimer);
      state.pollTimer = null;
    }
  }

  function parseProgressJson(data) {
    try {
      return JSON.parse(data);
    } catch (e) {
      return { status: 'idle' };
    }
  }

  // Last JSON object in a cockpit spawn buffer. The stream callback receives
  // the script output; the promise body is empty once a stream callback is set.
  function parseLastJsonObject(text) {
    if (text == null) return null;
    var raw = String(text);
    if (!raw) return null;
    try {
      return JSON.parse(raw);
    } catch (e) {
      var start = raw.lastIndexOf('{');
      if (start < 0) return null;
      try {
        return JSON.parse(raw.slice(start));
      } catch (e2) {
        return null;
      }
    }
  }

  function parseSpawnResult(streamed, resolved) {
    var fromStream = parseLastJsonObject(streamed);
    if (fromStream && typeof fromStream === 'object') return fromStream;
    var fromResolved = parseLastJsonObject(resolved);
    if (fromResolved && typeof fromResolved === 'object') return fromResolved;
    return { status: 'idle' };
  }

  function spawnFailureDetail(output, ex) {
    var parsed = null;
    if (output) {
      try {
        var text = String(output);
        var start = text.lastIndexOf('{');
        parsed = JSON.parse(start >= 0 ? text.slice(start) : text);
      } catch (e) {
        parsed = null;
      }
    }
    if (parsed && typeof parsed.error === 'string' && parsed.error) {
      return parsed.error;
    }
    if (ex && ex.message) {
      return ex.message;
    }
    if (ex && ex.exit_status) {
      return 'Exit code: ' + ex.exit_status + '.';
    }
    return 'unknown error';
  }

  function unescapeLogContent(str) {
    if (!str) return '';
    return str
      .replace(/\\n/g, '\n')
      .replace(/\\r/g, '\r')
      .replace(/\\"/g, '"')
      .replace(/\\\\/g, '\\');
  }

  function pollProgress() {
    if (state.uiState !== 'INSTALLING') return;

    var proc = cockpit.spawn([DISPATCH_PATH, 'update-progress', String(state.logOffset)], {
      err: 'out'
    });

    proc.then(function (data) {
      var payload = parseProgressJson(data);
      if (payload.logContent) {
        var chunk = unescapeLogContent(payload.logContent);
        if (chunk) {
          showOutput();
          appendOutput(chunk);
        }
      }
      if (payload.logOffset !== undefined) {
        state.logOffset = payload.logOffset;
      }

      if (payload.status === 'finished') {
        stopPolling();
        hideProgress();
        state.installExitCode = payload.exitCode !== undefined ? payload.exitCode : 1;
        state.uiState = (state.installExitCode === 0) ? 'FINISHED_SUCCESS' : 'FINISHED_FAILED';
        showFinishedState();
        if (state.installExitCode === 0) {
          state.releasesList = [];
          state.selectedVersion = null;
          hideReleasesList();
          hideReleaseNotes();
        }
        loadStatus();
      } else if (payload.status === 'running') {
        state.pollTimer = setTimeout(pollProgress, POLL_INTERVAL_MS);
      } else {
        stopPolling();
        state.uiState = 'IDLE';
        hideProgress();
        loadStatus();
      }
    });

    proc.catch(function () {
      state.pollTimer = setTimeout(pollProgress, POLL_INTERVAL_MS);
    });
  }

  function showFinishedState() {
    hideProgress();
    showOutput();
    if (state.uiState === 'FINISHED_SUCCESS') {
      setBadge('success', 'update installed');
      showStatus('success', 'Update installed successfully. Services have been restarted.');
    } else {
      setBadge('active', 'update failed');
      showStatus('error', 'Update failed. Exit code: ' + state.installExitCode + '. Check output below.');
    }
  }

  /* =====================================================================
   * Operations — check (list-releases), download, install (start-update + polling)
   * ===================================================================== */

  function resetFinishedState() {
    if (state.uiState !== 'FINISHED_SUCCESS' && state.uiState !== 'FINISHED_FAILED') {
      return;
    }
    state.uiState = 'IDLE';
    state.installExitCode = null;
    hideStatus();
    cockpit.spawn([DISPATCH_PATH, 'cleanup-update'], { err: 'out' }).catch(function () {});
  }

  function runOperationWithArgs(cmdArgs, statusMessage, onSuccess) {
    if (state.operationRunning) return;

    state.operationRunning = true;
    refreshUI();
    clearOutput();
    showOutput();
    showStatus('running', statusMessage);
    showProgress();

    var spawnArgs = [DISPATCH_PATH].concat(cmdArgs);
    var proc = cockpit.spawn(spawnArgs, {
      err: 'out'
    });

    state.currentProcess = proc;

    proc.stream(function (data) {
      appendOutput(data);
    });

    proc.then(function () {
      state.operationRunning = false;
      state.currentProcess = null;
      hideProgress();
      if (onSuccess) {
        onSuccess();
      }
      loadStatus();
    });

    proc.catch(function (ex) {
      state.operationRunning = false;
      state.currentProcess = null;
      hideProgress();
      var msg = 'Operation failed.';
      if (ex.exit_status) {
        msg += ' Exit code: ' + ex.exit_status + '.';
      }
      if (ex.message) {
        msg += ' ' + ex.message;
      }
      showStatus('error', msg);
      refreshUI();
      loadStatus();
    });
  }

  function recheckInstance() {
    if (state.operationRunning || state.uiState === 'INSTALLING') return;
    runOperationWithArgs(['verify-instance'], 'Verifying instance compatibility and configuration...', function () {
      showStatus('success', 'Pre-update instance check completed.');
    });
  }

  function checkForUpdates() {
    if (state.operationRunning || state.uiState === 'INSTALLING') return;
    resetFinishedState();

    state.operationRunning = true;
    state.releasesList = [];
    state.selectedVersion = null;
    hideReleasesList();
    hideReleaseNotes();
    hideStatus();
    refreshUI();
    showProgress();

    var cmd = [DISPATCH_PATH, 'list-releases'];
    if (state.includeBeta) {
      cmd.push('--include-prerelease');
    }

    var proc = cockpit.spawn(cmd);

    proc.then(function (data) {
      state.operationRunning = false;
      hideProgress();

      try {
        var result = JSON.parse(data);

        if (result.error) {
          showStatus('error', 'Update check failed: ' + result.error);
          loadStatus();
          return;
        }

        state.releasesList = result.releases || [];

        /* Update state.updateData from the response so version card refreshes */
        if (!state.updateData) state.updateData = {};
        state.updateData.currentVersion = result.currentVersion;
        state.updateData.lastCheck = result.lastCheck;
        if (state.releasesList.length > 0) {
          state.updateData.latestVersion = state.releasesList[0].version;
          state.updateData.available = true;
        } else {
          state.updateData.available = false;
        }

        renderReleasesList();
        autoSelectRecommended();
        refreshUI();

        if (state.releasesList.length > 0) {
          showStatus('success', state.releasesList.length + ' update(s) found.');
        } else if (state.updateData && state.updateData.stagedVersion && state.updateData.compatible !== false) {
          showStatus('success', 'No newer releases in this check. Downloaded update v' + state.updateData.stagedVersion + ' is still ready to install.');
        } else {
          showStatus('success', 'No updates available. You are up to date.');
        }
        loadStatus();
      } catch (e) {
        showStatus('error', 'Failed to parse update check result.');
        loadStatus();
      }
    });

    proc.catch(function (ex) {
      state.operationRunning = false;
      hideProgress();
      showStatus('error', 'Update check failed: ' + (ex.message || 'unknown error'));
      loadStatus();
    });
  }

  function downloadUpdate() {
    if (!state.selectedVersion || state.operationRunning || state.uiState === 'INSTALLING') return;
    resetFinishedState();

    var version = state.selectedVersion;
    runOperationWithArgs(
      ['download-update', '--version', version],
      'Downloading update v' + version + '...',
      function () {
        showStatus('success', 'Update v' + version + ' downloaded. Ready to install.');
      }
    );
  }

  function deleteDownload() {
    if (state.operationRunning || state.uiState === 'INSTALLING') {
      return;
    }
    resetFinishedState();

    var staged = (state.updateData && typeof state.updateData.stagedVersion === 'string')
      ? state.updateData.stagedVersion
      : '';
    if (!staged) return;

    var confirmed = window.confirm(
      'Delete downloaded update v' + staged + '? The installed application is not removed.'
    );
    if (!confirmed) return;

    var proc = cockpit.spawn([DISPATCH_PATH, 'discard-download'], {
      err: 'out'
    });
    var output = '';
    proc.stream(function (chunk) {
      output += chunk;
    });

    proc.then(function () {
      showStatus('success', 'Downloaded update v' + staged + ' deleted.');
      loadStatus();
    });

    proc.catch(function (ex) {
      showStatus('error', 'Could not delete the downloaded update. ' + spawnFailureDetail(output, ex));
    });
  }

  /* =====================================================================
   * Sudo password modal
   * ===================================================================== */

  // Moves update dialogs onto document.body so a scroll container cannot clip
  // position:fixed. Safe to call more than once; an element already on body stays put.
  function ensureUpdateDialogPortaled(el) {
    var sudoModal = document.getElementById('sudo-modal');
    var betaModal = document.getElementById('beta-modal');
    var agreementsModal = document.getElementById('agreements-modal');
    var nodes = [el, sudoModal, betaModal, agreementsModal];
    var i;
    for (i = 0; i < nodes.length; i++) {
      var node = nodes[i];
      if (node && node.parentNode !== document.body) {
        document.body.appendChild(node);
      }
    }
  }

  // Reads one staged agreement document. The dispatch falls back to en when
  // the requested locale is not in the manifest, and rejects paths outside it.
  function loadAgreementDocument(type, locale) {
    return new Promise(function (resolve, reject) {
      var proc = cockpit.spawn([DISPATCH_PATH, 'read-staged-agreement', type, locale], { err: 'out' });
      var output = '';
      proc.stream(function (chunk) { output += chunk; });
      proc.then(function (data) {
        var raw = output || data || '';
        try {
          resolve(JSON.parse(raw));
        } catch (e) {
          reject(e);
        }
      });
      proc.catch(function (ex) { reject(ex); });
    });
  }

  function agreementLocaleNames(gate, type) {
    var locales = gate && gate.locales && gate.locales[type] ? gate.locales[type] : {};
    var names = [];
    if (locales.en) names.push('en');
    if (locales.ru) names.push('ru');
    if (names.length === 0) names.push('en');
    return names;
  }

  function loadAgreementDocuments(gate) {
    var jobs = [];
    function add(type) {
      var names = agreementLocaleNames(gate, type);
      var i;
      for (i = 0; i < names.length; i++) {
        jobs.push({ type: type, locale: names[i] });
      }
    }
    if (gate.licenseNeedsAcceptance === true) add('license');
    if (gate.serviceNeedsAcceptance === true) add('service');
    state.agreementDocuments = { license: {}, service: {} };
    var chain = Promise.resolve();
    jobs.forEach(function (job) {
      chain = chain.then(function () {
        return loadAgreementDocument(job.type, job.locale).then(function (doc) {
          state.agreementDocuments[job.type][doc.locale || job.locale] = doc;
          if (doc.locale && doc.locale !== job.locale) {
            state.agreementDocuments[job.type][job.locale] = doc;
          }
        });
      });
    });
    return chain;
  }

  function agreementVersionLabel(current, required) {
    var fromLabel = current ? ('v' + current) : 'none';
    var toLabel = required ? ('v' + required) : 'none';
    return fromLabel + ' -> ' + toLabel;
  }

  function agreementDocFor(type, locale) {
    var bucket = state.agreementDocuments && state.agreementDocuments[type];
    if (!bucket) return null;
    return bucket[locale] || bucket.en || null;
  }

  function renderAgreementSection(type, sectionEl, versionsEl, summaryEl, textEl, shaEl) {
    var gate = state.pendingAgreementsGate || {};
    var needed = type === 'license' ? gate.licenseNeedsAcceptance === true : gate.serviceNeedsAcceptance === true;
    if (sectionEl) sectionEl.classList.toggle('hidden', !needed);
    if (!needed) return;
    var doc = agreementDocFor(type, state.agreementReviewLocale || 'en');
    var current = type === 'license' ? gate.currentLicenseVersion : gate.currentServiceVersion;
    var required = type === 'license' ? gate.requiredLicenseVersion : gate.requiredServiceVersion;
    if (versionsEl) versionsEl.textContent = agreementVersionLabel(current || '', required || '');
    if (summaryEl) summaryEl.textContent = doc && doc.changesSummary ? doc.changesSummary : '';
    if (textEl) textEl.textContent = doc && typeof doc.bodyText === 'string' ? doc.bodyText : '';
    if (shaEl) shaEl.textContent = doc && doc.sha256 ? ('SHA-256: ' + doc.sha256) : '';
  }

  function renderAgreementModal() {
    var gate = state.pendingAgreementsGate || {};
    if (els.agreementsStagedVersion) {
      els.agreementsStagedVersion.textContent = state.confirmedInstallVersion || '';
    }
    var org = gate.organizationName && String(gate.organizationName).trim();
    if (els.agreementAuthorityLabel) {
      els.agreementAuthorityLabel.textContent = 'I confirm that I have read the updated terms and am authorized to accept them on behalf of ' + (org || 'the organization') + '.';
    }
    renderAgreementSection('license', els.agreementLicenseSection, els.agreementLicenseVersions, els.agreementLicenseSummary, els.agreementLicenseText, els.agreementLicenseSha);
    renderAgreementSection('service', els.agreementServiceSection, els.agreementServiceVersions, els.agreementServiceSummary, els.agreementServiceText, els.agreementServiceSha);
    if (els.btnAgreementLocaleEn) {
      els.btnAgreementLocaleEn.classList.toggle('update-btn-primary', (state.agreementReviewLocale || 'en') === 'en');
      els.btnAgreementLocaleEn.classList.toggle('update-btn-secondary', (state.agreementReviewLocale || 'en') !== 'en');
    }
    if (els.btnAgreementLocaleRu) {
      els.btnAgreementLocaleRu.classList.toggle('update-btn-primary', state.agreementReviewLocale === 'ru');
      els.btnAgreementLocaleRu.classList.toggle('update-btn-secondary', state.agreementReviewLocale !== 'ru');
    }
    syncAgreementsAcceptButton();
  }

  function agreementsAcceptReady() {
    var gate = state.pendingAgreementsGate;
    if (!gate) return false;
    if (gate.licenseNeedsAcceptance === true && !(els.chkAcceptLicense && els.chkAcceptLicense.checked)) return false;
    if (gate.serviceNeedsAcceptance === true && !(els.chkAcceptService && els.chkAcceptService.checked)) return false;
    if (!(els.chkAcceptAuthority && els.chkAcceptAuthority.checked)) return false;
    return true;
  }

  function syncAgreementsAcceptButton() {
    if (!els.btnAgreementsAccept) return;
    els.btnAgreementsAccept.disabled = !agreementsAcceptReady();
  }

  function resetAgreementCheckboxes() {
    if (els.chkAcceptLicense) els.chkAcceptLicense.checked = false;
    if (els.chkAcceptService) els.chkAcceptService.checked = false;
    if (els.chkAcceptAuthority) els.chkAcceptAuthority.checked = false;
    syncAgreementsAcceptButton();
  }

  function hideAgreementsModal() {
    if (els.agreementsModal) els.agreementsModal.classList.add('hidden');
  }

  // Cancel leaves the installed version in place and does not open sudo.
  function cancelAgreements() {
    state.acceptedAgreementsLocale = null;
    state.pendingAgreementsGate = null;
    hideAgreementsModal();
  }

  function acceptAgreementsAndContinue() {
    if (!agreementsAcceptReady()) return;
    var stagedVersion = state.confirmedInstallVersion || '';
    state.acceptedAgreementsLocale = state.agreementReviewLocale || 'en';
    hideAgreementsModal();
    showSudoModal(stagedVersion);
  }

  function setAgreementReviewLocale(locale) {
    state.agreementReviewLocale = locale === 'ru' ? 'ru' : 'en';
    renderAgreementModal();
  }

  function openAgreementsModal(status, stagedVersion) {
    state.acceptedAgreementsLocale = null;
    state.agreementReviewLocale = 'en';
    state.pendingAgreementsGate = status.agreementsGate;
    state.confirmedInstallVersion = stagedVersion || '';
    resetAgreementCheckboxes();
    if (els.agreementsLoadError) {
      els.agreementsLoadError.textContent = '';
      els.agreementsLoadError.classList.add('hidden');
    }
    loadAgreementDocuments(status.agreementsGate).then(function () {
      renderAgreementModal();
      if (!els.agreementsModal) return;
      ensureUpdateDialogPortaled(els.agreementsModal);
      els.agreementsModal.classList.remove('hidden');
      if (els.btnAgreementsCancel) els.btnAgreementsCancel.focus();
    }).catch(function () {
      state.pendingAgreementsGate = null;
      state.acceptedAgreementsLocale = null;
      showStatus('error', 'Could not read the staged agreement text. The update was not started.');
    });
  }

  function renderSudoAgreementsSummary(stagedVersion) {
    var summary = document.getElementById('sudo-agreements-summary');
    if (!summary) return;
    var gate = state.updateData && state.updateData.agreementsGate;
    if (!gate) {
      summary.textContent = '';
      summary.classList.add('hidden');
      return;
    }
    if (state.acceptedAgreementsLocale) {
      summary.textContent = 'Updated agreements accepted for v' + stagedVersion + ' — will be recorded upon successful migration';
      summary.classList.remove('hidden');
      return;
    }
    if (gate.needsAcceptance !== true) {
      summary.textContent = 'Agreements already accepted in application';
      summary.classList.remove('hidden');
      return;
    }
    summary.textContent = '';
    summary.classList.add('hidden');
  }

  function showSudoModal(stagedVersion) {
    var modal = document.getElementById('sudo-modal');
    var input = document.getElementById('sudo-password-input');
    var errEl = document.getElementById('sudo-error');
    var versionEl = document.getElementById('sudo-install-version');
    if (!modal) return;
    state.confirmedInstallVersion = stagedVersion || '';
    ensureUpdateDialogPortaled(modal);
    if (errEl) errEl.classList.add('hidden');
    if (input) input.value = '';
    if (versionEl) versionEl.textContent = state.confirmedInstallVersion;
    renderSudoAgreementsSummary(state.confirmedInstallVersion);
    var confirmBtn = document.getElementById('btn-sudo-confirm');
    var needsWarningAck = !!(state.updateData && state.updateData.precheck && state.updateData.precheck.status === 'warnings');
    if (needsWarningAck) {
      if (els.sudoWarningsAckWrapper) els.sudoWarningsAckWrapper.classList.remove('hidden');
      if (els.chkAckWarnings) els.chkAckWarnings.checked = false;
      if (confirmBtn) confirmBtn.disabled = true;
    } else {
      if (els.sudoWarningsAckWrapper) els.sudoWarningsAckWrapper.classList.add('hidden');
      if (confirmBtn) confirmBtn.disabled = false;
    }
    modal.classList.remove('hidden');
    if (input) setTimeout(function () { input.focus(); }, 50);
  }

  function hideSudoModal() {
    var modal = document.getElementById('sudo-modal');
    if (modal) modal.classList.add('hidden');
  }

  // Persists the beta-channel preference and drops the in-memory release list.
  // The list belongs to the previous channel until the next check completes.
  function applyIncludeBeta(enabled) {
    state.includeBeta = enabled;
    state.releasesList = [];
    state.selectedVersion = null;
    hideReleasesList();
    hideReleaseNotes();
    refreshUI();

    var betaProc = cockpit.spawn([DISPATCH_PATH, 'set-include-beta', enabled ? 'true' : 'false'], {
      err: 'message'
    });

    betaProc.then(function () {
      loadStatus();
    });

    betaProc.catch(function (ex) {
      var msg = 'Could not save the beta setting.';
      if (ex && ex.message) {
        msg += ' ' + ex.message;
      }
      showStatus('error', msg);
      loadStatus();
    });
  }

  // Shows the beta warning. Checking the box does not enable beta until confirm.
  function showBetaModal() {
    if (!els.betaModal) return;
    ensureUpdateDialogPortaled(els.betaModal);
    els.betaModal.classList.remove('hidden');
    if (els.btnBetaCancel) els.btnBetaCancel.focus();
  }

  // Closes the beta warning without changing the saved preference.
  function hideBetaModal() {
    if (els.betaModal) els.betaModal.classList.add('hidden');
  }

  function verifySudoAndInstall() {
    var input = document.getElementById('sudo-password-input');
    var errEl = document.getElementById('sudo-error');
    var confirmBtn = document.getElementById('btn-sudo-confirm');
    var password = input ? input.value : '';

    if (state.updateData && state.updateData.precheck && state.updateData.precheck.status === 'warnings'
        && !(els.chkAckWarnings && els.chkAckWarnings.checked)) {
      if (errEl) {
        errEl.textContent = 'Please acknowledge the pre-update warnings before continuing.';
        errEl.classList.remove('hidden');
      }
      return;
    }

    if (!password) {
      if (errEl) { errEl.textContent = 'Password cannot be empty.'; errEl.classList.remove('hidden'); }
      return;
    }

    if (confirmBtn) confirmBtn.disabled = true;
    if (errEl) errEl.classList.add('hidden');

    var proc = cockpit.spawn([DISPATCH_PATH, 'verify-sudo'], { err: 'out' });
    proc.input(password + '\n');

    proc.then(function (data) {
      if (confirmBtn) confirmBtn.disabled = false;
      var result = {};
      try { result = JSON.parse(data); } catch (e) { result = { status: 'fail' }; }

      if (result.status === 'ok') {
        state.sudoPassword = password;
        hideSudoModal();
        launchInstallProcess();
      } else {
        if (errEl) { errEl.textContent = 'Incorrect password. Please try again.'; errEl.classList.remove('hidden'); }
        if (input) { input.value = ''; input.focus(); }
      }
    });

    proc.catch(function () {
      if (confirmBtn) confirmBtn.disabled = false;
      if (errEl) { errEl.textContent = 'Failed to verify password. Please try again.'; errEl.classList.remove('hidden'); }
    });
  }

  function launchInstallProcess() {
    var stagedVersion = state.confirmedInstallVersion || '';
    if (!stagedVersion) {
      showStatus('error', 'No downloaded update to install.');
      loadStatus();
      return;
    }

    state.uiState = 'INSTALLING';
    setBadge('active', 'installing...');
    clearOutput();
    showOutput();
    showStatus('running', 'Installing update v' + stagedVersion + '... You can navigate away — the update will continue in the background.');
    showProgress();
    setOutput('Starting update...\n');
    state.logOffset = 0;
    refreshUI();

    // One install process for the staged kit confirmed in the modal.
    // The first phase reads the sudo password from stdin, then it is dropped.
    var startArgs = [DISPATCH_PATH, 'start-update', stagedVersion];
    if (state.updateData && state.updateData.precheck && state.updateData.precheck.status === 'warnings'
        && els.chkAckWarnings && els.chkAckWarnings.checked) {
      startArgs.push('--ack-warnings');
    }
    if (state.acceptedAgreementsLocale) {
      startArgs.push('--accept-agreements', state.acceptedAgreementsLocale);
      state.acceptedAgreementsLocale = null;
    }
    var proc = cockpit.spawn(startArgs, {
      err: 'out'
    });
    if (state.sudoPassword) {
      proc.input(state.sudoPassword + '\n');
      state.sudoPassword = null;
    }
    var output = '';
    proc.stream(function (chunk) {
      output += chunk;
    });

    proc.then(function (data) {
      var payload = parseSpawnResult(output, data);
      if (payload.status === 'already_running' || payload.status === 'started') {
        state.uiState = 'INSTALLING';
        state.logOffset = 0;
        showOutput();
        showProgress();
        pollProgress();
        return;
      }
      state.uiState = 'IDLE';
      state.sudoPassword = null;
      hideProgress();
      var detail = payload.error || payload.message;
      if (!detail) {
        if (payload.status === 'mismatch') {
          detail = 'the staged update does not match the version just confirmed';
        } else if (payload.status) {
          detail = 'status ' + payload.status;
        } else {
          detail = 'the update did not start';
        }
      }
      showStatus('error', 'Failed to start update: ' + detail);
      loadStatus();
    });

    proc.catch(function (ex) {
      state.uiState = 'IDLE';
      state.sudoPassword = null;
      hideProgress();
      showStatus('error', 'Failed to start update: ' + spawnFailureDetail(output, ex));
      loadStatus();
    });
  }

  function installUpdate() {
    if (state.operationRunning || state.uiState === 'INSTALLING') return;

    resetFinishedState();
    refreshUI();

    var proc = cockpit.spawn([DISPATCH_PATH, 'read-status'], {
      err: 'out'
    });

    proc.then(function (data) {
      var status;
      try {
        status = JSON.parse(data);
      } catch (e) {
        showStatus('error', 'Could not read update status.');
        return;
      }

      state.updateData = status;
      refreshUI();

      if (status.precheck && status.precheck.status === 'blockers') {
        showStatus('error', 'Pre-update check found blocking issues. Resolve the blockers shown in the report and click Re-check instance.');
        return;
      }

      var stagedVersion = (typeof status.stagedVersion === 'string') ? status.stagedVersion : '';
      if (!stagedVersion) {
        showStatus('error', 'No downloaded update to install.');
        return;
      }

      if (status.compatible === false) {
        window.alert('This update cannot be installed directly from your current version. Please update to at least ' + (status.minVersion || 'the required version') + ' first.');
        return;
      }

      if (status.agreementsGate && status.agreementsGate.needsAcceptance === true) {
        openAgreementsModal(status, stagedVersion);
        return;
      }

      state.acceptedAgreementsLocale = null;
      showSudoModal(stagedVersion);
    });

    proc.catch(function (ex) {
      var msg = 'Could not read update status.';
      if (ex && ex.message) {
        msg += ' ' + ex.message;
      }
      showStatus('error', msg);
    });
  }

  /* =====================================================================
   * UI helpers
   * ===================================================================== */

  function showStatus(type, message) {
    els.operationStatus.textContent = message;
    els.operationStatus.className = 'update-status status-' + type;
    els.operationStatus.classList.remove('hidden');
  }

  function hideStatus() {
    els.operationStatus.classList.add('hidden');
    els.operationStatus.className = 'update-status hidden';
  }

  function showOutput() {
    els.outputWrapper.classList.remove('hidden');
  }

  function stripAnsi(str) {
    return str.replace(/\x1b\[[0-9;]*m/g, '');
  }

  function formatLogHtml(rawText) {
    var cleaned = stripAnsi(rawText);
    var lines = cleaned.split('\n');
    var formatted = [];
    var i;
    for (i = 0; i < lines.length; i++) {
      var line = escapeHtml(lines[i]);
      var phaseMatch = line.match(/^&gt;&gt; (phase [0-9]+\/[0-9]+)\s+(.*)$/);
      if (phaseMatch) {
        line = '<span class="update-log-phase"><span class="update-log-phase-num">&gt;&gt; '
          + phaseMatch[1]
          + '</span>  <span class="update-log-phase-title">'
          + phaseMatch[2]
          + '</span></span>';
      } else if (/^─{10,}$/.test(line)) {
        line = '<span class="update-log-rule">' + line + '</span>';
      } else if (/^.*===\s+.*\s+===.*$/.test(line)) {
        line = '<span class="update-log-banner">' + line + '</span>';
      }
      line = line.replace(/\[✓\]/g, '<span class="update-log-ok">[✓]</span>');
      line = line.replace(/\[✗\]/g, '<span class="update-log-fail">[✗]</span>');
      line = line.replace(/\[!\]/g, '<span class="update-log-warn">[!]</span>');
      formatted.push(line);
    }
    return formatted.join('\n');
  }

  function setOutput(text) {
    outputRawText = stripAnsi(text);
    els.output.innerHTML = formatLogHtml(outputRawText);
  }

  function appendOutput(text) {
    outputRawText += stripAnsi(text);
    els.output.innerHTML = formatLogHtml(outputRawText);
    els.output.scrollTop = els.output.scrollHeight;
  }

  function showCopyFeedback(label) {
    if (!els.btnCopyOutput) return;
    if (copyOutputTimer) {
      clearTimeout(copyOutputTimer);
      copyOutputTimer = null;
    }
    var gen = ++copyFeedbackGen;
    els.btnCopyOutput.textContent = label;
    copyOutputTimer = setTimeout(function () {
      if (gen !== copyFeedbackGen) return;
      if (els.btnCopyOutput) els.btnCopyOutput.textContent = 'Copy output';
      copyOutputTimer = null;
    }, 1500);
  }

  function clearCopyFeedback() {
    copyFeedbackGen++;
    if (copyOutputTimer) {
      clearTimeout(copyOutputTimer);
      copyOutputTimer = null;
    }
    if (els.btnCopyOutput) {
      els.btnCopyOutput.textContent = 'Copy output';
    }
  }

  function copyWithTextarea(text) {
    var ta = document.createElement('textarea');
    ta.value = text;
    ta.setAttribute('readonly', '');
    ta.style.position = 'fixed';
    ta.style.left = '-9999px';
    document.body.appendChild(ta);
    ta.select();
    var ok = false;
    try {
      ok = document.execCommand('copy');
    } catch (e) {
      ok = false;
    }
    document.body.removeChild(ta);
    return ok;
  }

  function copyOutput() {
    var text = outputRawText || (els.output ? els.output.textContent : '');
    if (!text) return;
    var genAtStart = copyFeedbackGen;
    function finish(ok) {
      if (genAtStart !== copyFeedbackGen) return;
      showCopyFeedback(ok ? 'Copied' : 'Copy failed');
    }
    if (navigator.clipboard && typeof navigator.clipboard.writeText === 'function') {
      navigator.clipboard.writeText(text).then(function () {
        finish(true);
      }).catch(function () {
        finish(copyWithTextarea(text));
      });
      return;
    }
    finish(copyWithTextarea(text));
  }

  function clearOutput() {
    outputRawText = '';
    clearCopyFeedback();
    els.output.innerHTML = '';
    els.outputWrapper.classList.add('hidden');
    hideStatus();
    hideProgress();
  }

  function showProgress() {
    els.progressWrapper.classList.remove('hidden');
    els.progressFill.classList.add('update-progress-indeterminate');
    els.progressText.textContent = 'Working...';
  }

  function hideProgress() {
    els.progressWrapper.classList.add('hidden');
    els.progressFill.classList.remove('update-progress-indeterminate');
  }

  function refreshSystemState() {
    loadStatus();
  }

  function isUpdatesSectionVisible() {
    var sec = document.getElementById('section-updates');
    return !!(sec && !sec.classList.contains('hidden'));
  }

  function refreshSystemStateOnFocus() {
    if (document.visibilityState === 'visible'
        && isUpdatesSectionVisible()
        && !state.operationRunning
        && state.uiState !== 'INSTALLING') {
      refreshSystemState();
    }
  }

  /* =====================================================================
   * Initialization — check update-progress first (reconnect)
   * ===================================================================== */

  function init() {
    els.currentVersion = document.getElementById('current-version');
    els.downloadedVersion = document.getElementById('downloaded-version');
    els.latestVersion = document.getElementById('latest-version');
    els.installedDate = document.getElementById('installed-date');
    els.lastUpdatedDate = document.getElementById('last-updated-date');
    els.lastCheck = document.getElementById('last-check');
    els.statusBadge = document.getElementById('update-status-badge');
    els.btnCheck = document.getElementById('btn-check');
    els.btnDownload = document.getElementById('btn-download');
    els.btnDeleteDownload = document.getElementById('btn-delete-download');
    els.btnInstall = document.getElementById('btn-install');
    els.btnCopyOutput = document.getElementById('btn-copy-output');
    els.btnClear = document.getElementById('btn-clear');
    els.operationStatus = document.getElementById('operation-status');
    els.progressWrapper = document.getElementById('progress-wrapper');
    els.progressFill = document.getElementById('progress-fill');
    els.progressText = document.getElementById('progress-text');
    els.outputWrapper = document.getElementById('output-wrapper');
    els.output = document.getElementById('output');
    els.releaseNotesWrapper = document.getElementById('release-notes-wrapper');
    els.releaseNotes = document.getElementById('release-notes');
    els.compatibilityWarning = document.getElementById('compatibility-warning');
    els.updatesGatedWarning = document.getElementById('updates-gated-warning');
    els.agreementsPendingNotice = document.getElementById('agreements-pending-notice');
    els.agreementsModal = document.getElementById('agreements-modal');
    els.agreementsStagedVersion = document.getElementById('agreements-staged-version');
    els.agreementsLoadError = document.getElementById('agreements-load-error');
    els.agreementLicenseSection = document.getElementById('agreement-license-section');
    els.agreementLicenseVersions = document.getElementById('agreement-license-versions');
    els.agreementLicenseSummary = document.getElementById('agreement-license-summary');
    els.agreementLicenseText = document.getElementById('agreement-license-text');
    els.agreementLicenseSha = document.getElementById('agreement-license-sha');
    els.agreementServiceSection = document.getElementById('agreement-service-section');
    els.agreementServiceVersions = document.getElementById('agreement-service-versions');
    els.agreementServiceSummary = document.getElementById('agreement-service-summary');
    els.agreementServiceText = document.getElementById('agreement-service-text');
    els.agreementServiceSha = document.getElementById('agreement-service-sha');
    els.agreementAuthorityLabel = document.getElementById('agreement-authority-label');
    els.chkAcceptLicense = document.getElementById('chk-accept-license');
    els.chkAcceptService = document.getElementById('chk-accept-service');
    els.chkAcceptAuthority = document.getElementById('chk-accept-authority');
    els.btnAgreementsCancel = document.getElementById('btn-agreements-cancel');
    els.btnAgreementsAccept = document.getElementById('btn-agreements-accept');
    els.btnAgreementLocaleEn = document.getElementById('btn-agreement-locale-en');
    els.btnAgreementLocaleRu = document.getElementById('btn-agreement-locale-ru');
    els.chkBeta = document.getElementById('chk-beta');
    els.betaModal = document.getElementById('beta-modal');
    els.btnBetaCancel = document.getElementById('btn-beta-cancel');
    els.btnBetaConfirm = document.getElementById('btn-beta-confirm');
    els.releasesWrapper = document.getElementById('releases-list-wrapper');
    els.releasesList = document.getElementById('releases-list');
    els.precheckWrapper = document.getElementById('precheck-report-wrapper');
    els.precheckBadge = document.getElementById('precheck-status-badge');
    els.precheckSummary = document.getElementById('precheck-summary');
    els.precheckList = document.getElementById('precheck-items-list');
    els.btnRecheck = document.getElementById('btn-recheck');
    els.sudoWarningsAckWrapper = document.getElementById('sudo-warnings-ack-wrapper');
    els.chkAckWarnings = document.getElementById('chk-ack-warnings');

    els.btnCheck.addEventListener('click', checkForUpdates);
    els.btnDownload.addEventListener('click', downloadUpdate);
    if (els.btnDeleteDownload) {
      els.btnDeleteDownload.addEventListener('click', deleteDownload);
    }
    els.btnInstall.addEventListener('click', installUpdate);
    if (els.btnRecheck) {
      els.btnRecheck.addEventListener('click', recheckInstance);
    }
    if (els.chkAckWarnings) {
      els.chkAckWarnings.addEventListener('change', function () {
        var confirmBtn = document.getElementById('btn-sudo-confirm');
        if (!confirmBtn) return;
        var needsAck = !!(state.updateData && state.updateData.precheck && state.updateData.precheck.status === 'warnings');
        if (!needsAck) {
          confirmBtn.disabled = false;
          return;
        }
        confirmBtn.disabled = !els.chkAckWarnings.checked;
      });
    }
    document.addEventListener('updates-panel-show', function () {
      refreshSystemState();
    });
    window.addEventListener('focus', refreshSystemStateOnFocus);
    document.addEventListener('visibilitychange', refreshSystemStateOnFocus);
    if (els.btnCopyOutput) {
      els.btnCopyOutput.addEventListener('click', copyOutput);
    }
    els.btnClear.addEventListener('click', function () {
      resetFinishedState();
      clearOutput();
      refreshUI();
    });

    // Sudo modal buttons
    var btnSudoCancel = document.getElementById('btn-sudo-cancel');
    var btnSudoConfirm = document.getElementById('btn-sudo-confirm');
    var sudoInput = document.getElementById('sudo-password-input');
    if (btnSudoCancel) {
      btnSudoCancel.addEventListener('click', hideSudoModal);
    }
    if (btnSudoConfirm) {
      btnSudoConfirm.addEventListener('click', verifySudoAndInstall);
    }
    if (sudoInput) {
      sudoInput.addEventListener('keydown', function (e) {
        if (e.key === 'Enter') verifySudoAndInstall();
        if (e.key === 'Escape') hideSudoModal();
      });
    }
    ensureUpdateDialogPortaled(document.getElementById('sudo-modal'));
    if (els.btnAgreementsCancel) {
      els.btnAgreementsCancel.addEventListener('click', cancelAgreements);
    }
    if (els.btnAgreementsAccept) {
      els.btnAgreementsAccept.addEventListener('click', acceptAgreementsAndContinue);
    }
    [els.chkAcceptLicense, els.chkAcceptService, els.chkAcceptAuthority].forEach(function (box) {
      if (!box) return;
      box.addEventListener('change', syncAgreementsAcceptButton);
    });
    if (els.btnAgreementLocaleEn) {
      els.btnAgreementLocaleEn.addEventListener('click', function () { setAgreementReviewLocale('en'); });
    }
    if (els.btnAgreementLocaleRu) {
      els.btnAgreementLocaleRu.addEventListener('click', function () { setAgreementReviewLocale('ru'); });
    }
    if (els.agreementsModal) {
      var agreementsBackdrop = els.agreementsModal.querySelector('.update-sudo-backdrop');
      if (agreementsBackdrop) {
        agreementsBackdrop.addEventListener('click', cancelAgreements);
      }
    }
    if (els.btnBetaCancel) {
      els.btnBetaCancel.addEventListener('click', hideBetaModal);
    }
    if (els.btnBetaConfirm) {
      els.btnBetaConfirm.addEventListener('click', function () {
        hideBetaModal();
        if (els.chkBeta) els.chkBeta.checked = true;
        applyIncludeBeta(true);
      });
    }
    if (els.betaModal) {
      var betaBackdrop = els.betaModal.querySelector('.update-sudo-backdrop');
      if (betaBackdrop) {
        betaBackdrop.addEventListener('click', hideBetaModal);
      }
    }
    document.addEventListener('keydown', function (e) {
      if (e.key !== 'Escape') return;
      if (els.agreementsModal && !els.agreementsModal.classList.contains('hidden')) {
        cancelAgreements();
        return;
      }
      if (!els.betaModal || els.betaModal.classList.contains('hidden')) return;
      hideBetaModal();
    });
    if (els.chkBeta) {
      els.chkBeta.addEventListener('change', function () {
        if (els.chkBeta.checked) {
          els.chkBeta.checked = false;
          showBetaModal();
          return;
        }
        applyIncludeBeta(false);
      });
    }

    var progressProc = cockpit.spawn([DISPATCH_PATH, 'update-progress', '0'], {
      err: 'out'
    });

    progressProc.then(function (data) {
      var payload = parseProgressJson(data);
      if (payload.status === 'running') {
        state.uiState = 'INSTALLING';
        setBadge('active', 'installing...');
        clearOutput();
        showOutput();
        showStatus('running', 'Update in progress. You can navigate away — the update will continue in the background.');
        showProgress();
        setOutput('Reconnecting to update output...\n');
        state.logOffset = 0;
        refreshUI();
        pollProgress();
      } else if (payload.status === 'finished') {
        state.installExitCode = payload.exitCode !== undefined ? payload.exitCode : 1;
        state.uiState = (state.installExitCode === 0) ? 'FINISHED_SUCCESS' : 'FINISHED_FAILED';
        clearOutput();
        if (payload.logContent) {
          appendOutput(unescapeLogContent(payload.logContent));
        }
        if (payload.logOffset !== undefined) {
          state.logOffset = payload.logOffset;
        }
        showFinishedState();
        loadStatus();
      } else {
        state.uiState = 'IDLE';
        loadStatus();
      }
    });

    progressProc.catch(function () {
      state.uiState = 'IDLE';
      loadStatus();
    });
  }

  if (document.readyState === 'loading') {
    document.addEventListener('DOMContentLoaded', init);
  } else {
    init();
  }

})();
