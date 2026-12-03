/* Version: 0.28.16
 * Purpose: Pure action flags for the Cockpit updates panel.
 * Decides check, install, download, delete, and re-check enablement, deleteVisible, deleteTitle,
 * and primaryAction (check, download, or install) from the staged kit, the selected release,
 * the pre-update check status, whether a releases list is on screen, and whether updates are allowed.
 * requiresAgreementAcceptance is true when a staged kit still needs updated agreements.
 * Install stays enabled in that case so Start update can open the agreements dialog first.
 * No host calls. Classic browser script; Node tests read it through module.exports.
 * File: helper.update.status.js
 *
 * Changes in v0.28.16:
 * - requiresAgreementAcceptance is true only when a staged kit has agreementsNeedsAcceptance true.
 * - install stays enabled for that kit when updates are allowed and nothing else blocks install, so acceptance happens before the sudo dialog.
 *
 * Changes in v0.28.13:
 * - updatesAllowed false disables check, download, install, and re-check. Delete stays available for a staged kit that is not busy.
 *
 * Changes in v0.28.8:
 * - updatePanelActions returns deleteVisible, deleteLabel Delete, and deleteTitle (Delete downloaded update v<staged>, or Delete download when nothing is staged).
 * - primaryAction is install when the staged kit can be installed, download when another compatible release is selected, otherwise check. Busy disables buttons without changing primaryAction.
 *
 * Changes in v0.28.5:
 * - updatePanelActions disables install when precheckStatus is blockers, enables re-check for a staged kit that is not busy, and requires a warning acknowledgement when precheckStatus is warnings.
 *
 * Changes in v0.26.3:
 * - updatePanelActions: check stays enabled unless the panel is busy. Its label is Check updates until a releases list is showing, then Refresh updates list.
 * - installLabel is Start update, with the staged version when a kit is downloaded.
 *
 * Changes in v0.24.5:
 * - updatePanelActions: install, download, and delete flags and labels, plus fallback release notes.
 */

function versionString(value) {
  return typeof value === 'string' ? value : '';
}

function updatePanelActions(input) {
  var stagedVersion = versionString(input.stagedVersion);
  var latestVersion = versionString(input.latestVersion);
  var selectedVersion = versionString(input.selectedVersion);
  var hasStaged = stagedVersion !== '';
  var hasSelected = selectedVersion !== '';
  var busy = input.busy === true;
  var precheckStatus = versionString(input.precheckStatus);
  var hasBlockers = precheckStatus === 'blockers';
  var hasWarnings = precheckStatus === 'warnings';
  var canInstall = hasStaged && input.stagedCompatible !== false && !hasBlockers;
  var canDownload = hasSelected && input.selectedCompatible !== false && selectedVersion !== stagedVersion;
  var primaryAction = canInstall ? 'install' : (canDownload ? 'download' : 'check');
  var updatesAllowed = input.updatesAllowed !== false;
  var requiresAgreementAcceptance = hasStaged && input.agreementsNeedsAcceptance === true;
  var checkEnabled = !busy;
  var downloadEnabled = canDownload && !busy;
  // Acceptance does not disable install. The click opens the agreements dialog before sudo.
  var installEnabled = canInstall && !busy;
  var recheckEnabled = hasStaged && !busy;
  var deleteEnabled = hasStaged && !busy;
  var deleteVisible = hasStaged;
  if (!updatesAllowed) {
    checkEnabled = false;
    downloadEnabled = false;
    installEnabled = false;
    recheckEnabled = false;
    deleteEnabled = hasStaged && !busy;
    deleteVisible = hasStaged;
  }

  return {
    checkEnabled: checkEnabled,
    checkLabel: input.hasList === true ? 'Refresh updates list' : 'Check updates',
    installEnabled: installEnabled,
    installLabel: hasStaged ? ('Start update v' + stagedVersion) : 'Start update',
    installVersion: stagedVersion,
    recheckEnabled: recheckEnabled,
    requiresWarningAck: hasStaged && hasWarnings,
    requiresAgreementAcceptance: requiresAgreementAcceptance,
    downloadEnabled: downloadEnabled,
    deleteVisible: deleteVisible,
    deleteEnabled: deleteEnabled,
    deleteLabel: 'Delete',
    deleteTitle: hasStaged ? ('Delete downloaded update v' + stagedVersion) : 'Delete download',
    primaryAction: primaryAction,
    showFallbackNotes: input.hasList === false && (!hasStaged || stagedVersion === latestVersion)
  };
}

if (typeof module !== 'undefined' && module.exports) {
  module.exports = { updatePanelActions };
}
