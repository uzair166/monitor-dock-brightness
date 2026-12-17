#!/usr/bin/env node
import { spawnSync, execFileSync } from 'node:child_process';
import { existsSync } from 'node:fs';
import { homedir } from 'node:os';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { candidateApps, CLI_PATH, install } from '../lib/install.mjs';

const packageRoot = join(dirname(fileURLToPath(import.meta.url)), '..');
const args = process.argv.slice(2);

if (args[0] === 'install') {
  try {
    const to = args.indexOf('--to');
    const app = install({ packageRoot, folder: to >= 0 ? args[to + 1] : undefined });
    execFileSync('/usr/bin/open', [app]);
    console.log('Monitor Dock Brightness is in your menu bar.');
  } catch (error) {
    console.error(`error: ${error.message}`);
    process.exit(1);
  }
  process.exit(0);
}

const app = candidateApps(homedir()).find(existsSync);
if (!app) {
  console.error('The app isn\'t installed yet. Run: monitor-dock-brightness install');
  process.exit(1);
}
const result = spawnSync(join(app, CLI_PATH), args, { stdio: 'inherit' });
process.exit(result.status ?? 1);
