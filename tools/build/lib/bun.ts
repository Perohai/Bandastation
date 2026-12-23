import { mkdirSync } from 'node:fs';
import Juke from '../juke/index.js';

const ensuredInstallFolders = new Set<string>();

export function bun(dir: string, ...args: any[]): Promise<Juke.ExecReturn> {
  if (!ensuredInstallFolders.has(dir)) {
    mkdirSync(`${dir}/node_modules/`, { recursive: true });
    ensuredInstallFolders.add(dir);
  }

  return Juke.exec('bun', [...args.filter((arg) => typeof arg === 'string')], {
    cwd: dir,
    shell: true,
  });
}
