import { createHash } from 'node:crypto';
import { execFileSync } from 'node:child_process';
import { existsSync, mkdtempSync, readFileSync, rmSync, cpSync, accessSync, constants } from 'node:fs';
import { homedir, tmpdir } from 'node:os';
import { join } from 'node:path';

export const APP_NAME = 'Monitor Dock Brightness.app';
export const BUNDLE_ID = 'io.github.uzair166.MonitorDockBrightness';
export const CLI_PATH = 'Contents/MacOS/monitor-dock-brightness';

/** Where to put the app: /Applications if writable, otherwise ~/Applications. */
export function destinationFolder({ isWritable, home }) {
  return isWritable('/Applications') ? '/Applications' : join(home, 'Applications');
}

/** Folders that may hold an installed copy, in the order to try. */
export function candidateApps(home) {
  return [join('/Applications', APP_NAME), join(home, 'Applications', APP_NAME)];
}

export function sha256(path) {
  return createHash('sha256').update(readFileSync(path)).digest('hex');
}

/** What to do with an existing app at the destination: replace only our own app. */
export function replacementPlan({ exists, bundleId }) {
  if (!exists) return 'fresh';
  return bundleId === BUNDLE_ID ? 'replace' : 'refuse';
}

function writable(path) {
  try { accessSync(path, constants.W_OK); return true; } catch { return false; }
}

function bundleIdOf(app) {
  try {
    return execFileSync('/usr/libexec/PlistBuddy', ['-c', 'Print :CFBundleIdentifier', join(app, 'Contents/Info.plist')], { encoding: 'utf8' }).trim();
  } catch { return null; }
}

/** Verifies the bundled notarized zip and installs the app. Returns the installed app path. */
export function install({ packageRoot, folder: chosenFolder, log = console.log }) {
  const release = JSON.parse(readFileSync(join(packageRoot, 'release.json'), 'utf8'));
  const zip = join(packageRoot, 'vendor', release.zip);
  if (sha256(zip) !== release.sha256) throw new Error('The bundled app archive does not match its pinned digest. Reinstall the package.');

  const staging = mkdtempSync(join(tmpdir(), 'monitor-dock-brightness-'));
  try {
    execFileSync('/usr/bin/ditto', ['-x', '-k', zip, staging]);
    const staged = join(staging, APP_NAME);
    execFileSync('/usr/bin/codesign', ['--verify', '--deep', '--strict', staged]);
    execFileSync('/usr/sbin/spctl', ['--assess', '--type', 'execute', staged]);

    const folder = chosenFolder ?? destinationFolder({ isWritable: writable, home: homedir() });
    const target = join(folder, APP_NAME);
    const plan = replacementPlan({ exists: existsSync(target), bundleId: existsSync(target) ? bundleIdOf(target) : null });
    if (plan === 'refuse') throw new Error(`${target} exists and isn't this app; move it aside first.`);
    if (plan === 'replace') {
      try { execFileSync('/usr/bin/osascript', ['-e', `tell application id "${BUNDLE_ID}" to quit`]); } catch {}
      rmSync(target, { recursive: true, force: true });
    }
    cpSync(staged, target, { recursive: true, verbatimSymlinks: true });
    log(`Installed ${target}`);
    return target;
  } finally {
    rmSync(staging, { recursive: true, force: true });
  }
}
