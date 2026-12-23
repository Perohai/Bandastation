#!/usr/bin/env bun

/**
 * Build script for /tg/station 13 codebase.
 *
 * This script uses Juke Build, read the docs here:
 * https://github.com/stylemistake/juke-build
 */

import { randomUUID } from 'node:crypto';
import fs from 'node:fs';
import path from 'node:path';
import Bun from 'bun';
import Juke, { type ExecutionContext } from './juke/index.js';
import { bun } from './lib/bun';
import { DreamDaemon, DreamMaker, NamedVersionFile } from './lib/byond';
import { downloadFile } from './lib/download';
import { formatDeps } from './lib/helpers';
import { prependDefines } from './lib/tgs';

export const TGS_MODE = process.env.CBT_BUILD_MODE === 'TGS';

export const DME_NAME = 'tgstation';

Juke.chdir('../..', import.meta.url);

const dependencies: Record<string, string> = await Bun.file('dependencies.sh')
  .text()
  .then(formatDeps)
  .catch((err) => {
    Juke.logger.error(
      'Failed to read dependencies.sh, please ensure it exists and is formatted correctly.',
    );
    Juke.logger.error(err);
    throw new Juke.ExitCode(1);
  });

// Canonical path for the cutter exe at this moment
function getCutterPath() {
  const ver = dependencies.CUTTER_VERSION;
  const suffix = process.platform === 'win32' ? '.exe' : '';
  const file_ver = ver.split('.').join('-');

  return `tools/icon_cutter/cache/hypnagogic${file_ver}${suffix}`;
}

const cutter_path = getCutterPath();

const define_params_file = 'data/last_define_params.json'

// Have compilation defines changed since last build?
async function defineParametersChanged(defines: string[]): Promise<boolean> {
  const defines_string = JSON.stringify(defines);
  const params_file = Bun.file(define_params_file);
  if(!await params_file.exists()) {
    await params_file.write(defines_string);
    return true;
  }
  const last_params = await params_file.text();
  await params_file.write(defines_string);
  return last_params !== defines_string;
}

export const DefineParameter = new Juke.Parameter({
  type: 'string[]',
  alias: 'D',
});

export const PortParameter = new Juke.Parameter({
  type: 'string',
  alias: 'p',
});

export const DmVersionParameter = new Juke.Parameter({
  type: 'string',
});

export const CiParameter = new Juke.Parameter({ type: 'boolean' });

export const ForceRecutParameter = new Juke.Parameter({
  type: 'boolean',
  name: 'force-recut',
});

export const SkipIconCutter = new Juke.Parameter({
  type: 'boolean',
  name: 'skip-icon-cutter',
});

export const ReuseRscParameter = new Juke.Parameter({
  type: 'boolean',
  name: 'reuse-rsc',
});

export const WarningParameter = new Juke.Parameter({
  type: 'string[]',
  alias: 'W',
});

export const NoWarningParameter = new Juke.Parameter({
  type: 'string[]',
  alias: 'I',
});

export const CutterTarget = new Juke.Target({
  onlyWhen: () => {
    const files = Juke.glob(cutter_path);
    return files.length === 0;
  },
  executes: async () => {
    const repo = dependencies.CUTTER_REPO;
    const ver = dependencies.CUTTER_VERSION;
    const suffix = process.platform === 'win32' ? '.exe' : '';
    const download_from = `https://github.com/${repo}/releases/download/${ver}/hypnagogic${suffix}`;
    // We're delaying "comitting" to the final filename here in case downloading fails/is interrupted
    const temp_path = `${cutter_path}_temp`; // yes this means its file extension is .exe_temp I don't really care
    await downloadFile(download_from, temp_path);
    fs.copyFileSync(temp_path, cutter_path);
    fs.rmSync(temp_path);
    if (process.platform !== 'win32') {
      await Juke.exec('chmod', ['+x', cutter_path]);
    }
  },
});

let cachedRuNameInputs: string[] | null = null;
function getRuNameInputs(): string[] {
  if (cachedRuNameInputs === null) {
    const inputs: string[] = [];
    const walk = (dir: string) => {
      inputs.push(dir);
      for (const entry of fs.readdirSync(dir, { withFileTypes: true })) {
        const full = `${dir}/${entry.name}`;
        if (entry.isDirectory()) {
          walk(full);
        } else if (entry.isFile() && entry.name.endsWith('.toml')) {
          inputs.push(full);
        }
      }
    };
    walk('modular_bandastation/translations/public/ru_names');
    cachedRuNameInputs = inputs;
  }
  return cachedRuNameInputs;
}

type PackageManifest = {
  workspaces?: string[] | { packages?: string[] };
  dependencies?: Record<string, string>;
  devDependencies?: Record<string, string>;
};

function readPackageManifest(packageJsonPath: string): PackageManifest {
  return JSON.parse(fs.readFileSync(packageJsonPath, 'utf-8')) as PackageManifest;
}

function getWorkspaceManifestPaths(packageJsonPath: string): string[] {
  const normalizedRoot = packageJsonPath.replace(/\\/g, '/');
  const rootDir = path.posix.dirname(normalizedRoot);
  const rootPkg = readPackageManifest(normalizedRoot);
  const workspaceGlobs = Array.isArray(rootPkg.workspaces)
    ? rootPkg.workspaces
    : (rootPkg.workspaces?.packages ?? []);
  const manifests = new Set<string>([normalizedRoot]);
  const exclusions: Bun.Glob[] = [];

  for (const rawPattern of workspaceGlobs) {
    const pattern = rawPattern.replace(/\\/g, '/').replace(/\/+$/, '');
    if (!pattern) {
      continue;
    }
    if (pattern.startsWith('!')) {
      const inner = pattern.slice(1).replace(/\/+$/, '');
      if (inner) {
        exclusions.push(
          new Bun.Glob(path.posix.join(rootDir, inner, 'package.json')),
        );
      }
      continue;
    }
    for (const match of Juke.glob(
      path.posix.join(rootDir, pattern, 'package.json'),
    )) {
      manifests.add(match.replace(/\\/g, '/'));
    }
  }

  return [...manifests]
    .filter(
      (manifest) =>
        manifest === normalizedRoot || !exclusions.some((g) => g.match(manifest)),
    )
    .sort();
}

function hasAllDeclaredPackages(
  packageJsonPath: string,
  nodeModulesDir: string,
  manifests: string[],
): boolean {
  const rootDir = path.posix.dirname(packageJsonPath.replace(/\\/g, '/'));
  const hoistedCache = new Map<string, boolean>();
  for (const manifest of manifests) {
    const pkgDir = path.posix.dirname(manifest);
    const pkg = readPackageManifest(manifest);
    const names = new Set([
      ...Object.keys(pkg.dependencies ?? {}),
      ...Object.keys(pkg.devDependencies ?? {}),
    ]);
    for (const name of names) {
      let hoistedOk = hoistedCache.get(name);
      if (hoistedOk === undefined) {
        hoistedOk = fs.existsSync(`${nodeModulesDir}/${name}/package.json`);
        hoistedCache.set(name, hoistedOk);
      }
      if (hoistedOk) {
        continue;
      }
      if (
        pkgDir === rootDir ||
        !fs.existsSync(`${pkgDir}/node_modules/${name}/package.json`)
      ) {
        return false;
      }
    }
  }
  return true;
}

function isNodeModulesStampValid(
  stampPath: string,
  packageJsonPath: string,
  lockPath: string,
  nodeModulesDir: string,
): boolean {
  try {
    const stamp = JSON.parse(fs.readFileSync(stampPath, 'utf-8')) as {
      lockMtimeMs?: number;
      lockSize?: number;
      entryCount?: number;
      manifests?: string[];
    };
    const lockStat = fs.statSync(lockPath);
    if (
      stamp.lockMtimeMs !== lockStat.mtimeMs ||
      stamp.lockSize !== lockStat.size
    ) {
      return false;
    }
    const entries = fs
      .readdirSync(nodeModulesDir)
      .filter((name) => !name.startsWith('.juke-'));
    if (entries.length !== stamp.entryCount) {
      return false;
    }
    const manifests = getWorkspaceManifestPaths(packageJsonPath);
    if (
      !Array.isArray(stamp.manifests) ||
      stamp.manifests.length !== manifests.length ||
      !stamp.manifests.every((manifest, idx) => manifest === manifests[idx])
    ) {
      return false;
    }
    return hasAllDeclaredPackages(packageJsonPath, nodeModulesDir, manifests);
  } catch {
    return false;
  }
}

function writeNodeModulesStamp(
  stampPath: string,
  packageJsonPath: string,
  lockPath: string,
  nodeModulesDir: string,
): void {
  const lockStat = fs.statSync(lockPath);
  const entryCount = fs
    .readdirSync(nodeModulesDir)
    .filter((name) => !name.startsWith('.juke-')).length;
  const manifests = getWorkspaceManifestPaths(packageJsonPath);
  fs.writeFileSync(
    stampPath,
    JSON.stringify({
      lockMtimeMs: lockStat.mtimeMs,
      lockSize: lockStat.size,
      entryCount,
      manifests,
    }),
  );
}

let cachedIconCutterConfigs: string[] | null = null;
function getIconCutterConfigs(): string[] {
  if (cachedIconCutterConfigs === null) {
    const configs: string[] = [];
    const walk = (dir: string) => {
      for (const entry of fs.readdirSync(dir, { withFileTypes: true })) {
        const full = `${dir}/${entry.name}`;
        if (entry.isDirectory()) {
          walk(full);
        } else if (
          entry.isFile() &&
          (entry.name.endsWith('.png.toml') || entry.name.endsWith('.dmi.toml'))
        ) {
          configs.push(full);
        }
      }
    };
    walk('icons');
    cachedIconCutterConfigs = configs;
  }
  return cachedIconCutterConfigs;
}

let cachedBtSources: string[] | null = null;
function getBtSources(): string[] {
  if (cachedBtSources === null) {
    cachedBtSources = Juke.glob('code/**/*.bt.json');
  }
  return cachedBtSources;
}

let cachedBtCompanionDms: string[] | null = null;
function getBtCompanionDms(): string[] {
  if (cachedBtCompanionDms === null) {
    const dirs = new Set<string>();
    for (const file of getBtSources()) {
      const idx = file.lastIndexOf('/');
      if (idx !== -1) {
        dirs.add(file.slice(0, idx));
      }
    }
    const dmFiles: string[] = [];
    for (const dir of dirs) {
      try {
        for (const entry of fs.readdirSync(dir, { withFileTypes: true })) {
          if (entry.isFile() && entry.name.endsWith('.dm')) {
            dmFiles.push(`${dir}/${entry.name}`);
          }
        }
      } catch {}
    }
    cachedBtCompanionDms = dmFiles;
  }
  return cachedBtCompanionDms;
}

function getModularDmInputs(): string[] {
  const inputs: string[] = [];
  const walkExcludingRuNames = (dir: string, skipPath: string) => {
    inputs.push(dir);
    for (const entry of fs.readdirSync(dir, { withFileTypes: true })) {
      const rel = `${dir}/${entry.name}`;
      if (rel === skipPath) {
        continue;
      }
      if (entry.isDirectory()) {
        if (skipPath.startsWith(`${rel}/`)) {
          walkExcludingRuNames(rel, skipPath);
        } else {
          inputs.push(`${rel}/**`);
        }
      } else if (entry.isFile()) {
        inputs.push(rel);
      }
    }
  };
  walkExcludingRuNames(
    'modular_bandastation',
    'modular_bandastation/translations/public/ru_names',
  );
  return inputs;
}

export const RuNamesMergeTarget = new Juke.Target({
  inputs: () => [
    'tools/translations/merge_ru_names.py',
    'tools/translations/ru_names_header.toml',
    ...getRuNameInputs(),
  ],
  outputs: ['modular_bandastation/translations/public/ru_names.toml'],
  executes: async () => {
    const python =
      process.platform === 'win32' ? 'tools/bootstrap/python.bat' : 'python3';
    await Juke.exec(python, [
      'tools/translations/merge_ru_names.py',
      'tools/translations/ru_names_header.toml',
      'modular_bandastation/translations/public/ru_names',
      'modular_bandastation/translations/public/ru_names.toml',
    ]);
  },
});

export const IconCutterTarget = new Juke.Target({
  parameters: [ForceRecutParameter],
  dependsOn: () => [CutterTarget],
  inputs: () => {
    const existing_configs = getIconCutterConfigs();
    return [
      'cutter_templates/**/*.toml',
      cutter_path,
      ...existing_configs,
      ...existing_configs.map((file) => file.replace('.toml', '')),
    ];
  },
  outputs: ({ get }) => {
    if (get(ForceRecutParameter)) return [];
    return getIconCutterConfigs()
      .map((file) => file.replace('.png.toml', '.dmi'))
      .map((file) => file.replace('.dmi.toml', '.png'));
  },
  executes: async () => {
    await Juke.exec(cutter_path, [
      '--dont-wait',
      '--templates',
      'cutter_templates',
      'icons',
    ]);
  },
});

export const DmMapsIncludeTarget = new Juke.Target({
  executes: async () => {
    const folders = [
      ...Juke.glob('_maps/map_files/**/modular_pieces/*.dmm'),
      ...Juke.glob('_maps/RandomRuins/**/*.dmm'),
      ...Juke.glob('_maps/RandomZLevels/**/*.dmm'),
      ...Juke.glob('_maps/shuttles/**/*.dmm'),
      ...Juke.glob('_maps/templates/**/*.dmm'),
    ];
    const content = `${folders
      .map((file) => file.replace('_maps/', ''))
      .map((file) => `#include "${file}"`)
      .join('\n')}\n`;
    fs.writeFileSync('_maps/templates.dm', content);
  },
});

export const BehaviorTreeCompilerTarget = new Juke.Target({
  inputs: () => [
    'tools/build_bt.py',
    ...getBtSources(),
    ...getBtCompanionDms(),
    'code/__DEFINES/**/*.dm',
  ],
  outputs: () => {
    return getBtSources().map((file) => {
      const rel = file.replace(/\.bt\.json$/, '');
      return `build/behavior_trees/${rel}.bt.compiled.json`;
    });
  },
  executes: async () => {
    const suffix = process.platform === 'win32' ? '.bat' : '';
    await Juke.exec(`tools/bootstrap/python${suffix}`, ['tools/build_bt.py']);
  },
});

export const DmTarget = new Juke.Target({
  parameters: [
    DefineParameter,
    DmVersionParameter,
    WarningParameter,
    NoWarningParameter,
    SkipIconCutter,
  ],
  dependsOn: ({ get }) => [
    RuNamesMergeTarget, // BANDASTATION EDIT: Merge ru_names
    get(DefineParameter).includes('ALL_TEMPLATES') && DmMapsIncludeTarget,
    !get(SkipIconCutter) && IconCutterTarget,
    BehaviorTreeCompilerTarget,
  ],
  inputs: ({ get }) => [
    `${DME_NAME}.dme`,
    'modular_bandastation/modular_bandastation.dme',
    'modular_bandastation/translations/public/ru_names.toml',
    'tgui/public/tgui.html',
    NamedVersionFile,
    '_maps/map_files/generic/**',
    '_maps/**/*.dm',
    get(DefineParameter).includes('ALL_MAPS') && '_maps/map_files/**/*.dmm',
    'code/**',
    'html/**',
    'icons/**',
    'interface/**',
    ...getModularDmInputs(),
    'sound/**',
  ],
  outputs: async ({ get }) => {
    if (get(DmVersionParameter) || await defineParametersChanged(get(DefineParameter))) {
      // Always rebuild when a dm version is provided or CLI defines have changed from last run
      return [];
    }
    return [`${DME_NAME}.dmb`, `${DME_NAME}.rsc`];
  },
  executes: async ({ get }) => {
    await DreamMaker(`${DME_NAME}.dme`, {
      defines: ['CBT', ...get(DefineParameter)],
      warningsAsErrors: get(WarningParameter).includes('error'),
      ignoreWarningCodes: get(NoWarningParameter),
      namedDmVersion: get(DmVersionParameter),
    });
  },
});

async function runTemporaryWorld(
  { get }: ExecutionContext,
  mode: 'CIBUILDING' | 'AUTOWIKI',
) {
  // Keep relative includes working without sharing files with other test runners.
  const base = `${DME_NAME}-${randomUUID()}.test`;
  fs.copyFileSync(`${DME_NAME}.dme`, `${base}.dme`, fs.constants.COPYFILE_EXCL);
  if (get(ReuseRscParameter) && fs.existsSync(`${DME_NAME}.rsc`)) {
    fs.copyFileSync(`${DME_NAME}.rsc`, `${base}.rsc`);
  }
  try {
    await DreamMaker(`${base}.dme`, {
      defines: ['CBT', mode, ...get(DefineParameter)],
      warningsAsErrors: get(WarningParameter).includes('error'),
      ignoreWarningCodes: get(NoWarningParameter),
      namedDmVersion: get(DmVersionParameter),
    });
    if (mode === 'AUTOWIKI') {
      Juke.rm('data/autowiki_edits.txt');
      Juke.rm('data/autowiki_files', { recursive: true });
    }
    Juke.rm('data/logs/ci', { recursive: true });
    const options = {
      dmbFile: `${base}.dmb`,
      console: true,
      namedDmVersion: get(DmVersionParameter),
    };
    await DreamDaemon(
      options,
      '-close',
      '-invisible',
      '-trusted',
      '-verbose',
      '-params',
      'log-directory=ci',
    );
  } finally {
    for (const extension of ['dme', 'dmb', 'rsc']) {
      const file = `${base}.${extension}`;
      try {
        fs.rmSync(file, { force: true });
      } catch (error) {
        Juke.logger.warn(`Could not remove temporary file '${file}':`, error);
      }
    }
  }
}

export const DmTestTarget = new Juke.Target({
  parameters: [
    DefineParameter,
    DmVersionParameter,
    WarningParameter,
    NoWarningParameter,
    ReuseRscParameter,
  ],
  dependsOn: ({ get }) => [
    RuNamesMergeTarget,
    get(DefineParameter).includes('ALL_TEMPLATES') && DmMapsIncludeTarget,
    IconCutterTarget,
  ],
  executes: async (context) => {
    await runTemporaryWorld(context, 'CIBUILDING');
    try {
      const cleanRun = fs.readFileSync('data/logs/ci/clean_run.lk', 'utf-8');
      console.log(cleanRun);
    } catch (err) {
      Juke.logger.error('Test run was not clean, exiting');
      throw new Juke.ExitCode(1);
    }
  },
});

export const AutowikiTarget = new Juke.Target({
  parameters: [
    DefineParameter,
    DmVersionParameter,
    WarningParameter,
    NoWarningParameter,
    ReuseRscParameter,
  ],
  dependsOn: ({ get }) => [
    RuNamesMergeTarget, // BANDASTATION EDIT: Merge ru_names
    get(DefineParameter).includes('ALL_TEMPLATES') && DmMapsIncludeTarget,
    IconCutterTarget,
  ],
  outputs: ['data/autowiki_edits.txt'],
  executes: async (context) => {
    await runTemporaryWorld(context, 'AUTOWIKI');
    if (!fs.existsSync('data/autowiki_edits.txt')) {
      Juke.logger.error('Autowiki did not generate an output, exiting');
      throw new Juke.ExitCode(1);
    }
  },
});

const BUN_STAMP_PATH = 'tgui/node_modules/.juke-bun-stamp';
const BIOME_STAMP_PATH = 'node_modules/.juke-biome-stamp';

export const BunTarget = new Juke.Target({
  parameters: [CiParameter],
  inputs: () => [
    'tgui/bun.lock',
    ...getWorkspaceManifestPaths('tgui/package.json'),
  ],
  outputs: ({ get }) =>
    !get(CiParameter) &&
    isNodeModulesStampValid(
      BUN_STAMP_PATH,
      'tgui/package.json',
      'tgui/bun.lock',
      'tgui/node_modules',
    )
      ? [BUN_STAMP_PATH]
      : [],
  executes: async () => {
    await bun('./tgui', 'install', '--frozen-lockfile', '--ignore-scripts');
    writeNodeModulesStamp(
      BUN_STAMP_PATH,
      'tgui/package.json',
      'tgui/bun.lock',
      'tgui/node_modules',
    );
  },
});

export const BiomeInstallTarget = new Juke.Target({
  parameters: [CiParameter],
  dependsOn: [BunTarget],
  inputs: ['package.json', 'bun.lock'],
  outputs: ({ get }) =>
    !get(CiParameter) &&
    isNodeModulesStampValid(
      BIOME_STAMP_PATH,
      'package.json',
      'bun.lock',
      'node_modules',
    )
      ? [BIOME_STAMP_PATH]
      : [],
  executes: async () => {
    await bun('.', 'install');
    writeNodeModulesStamp(
      BIOME_STAMP_PATH,
      'package.json',
      'bun.lock',
      'node_modules',
    );
  },
});

export const TgFontTarget = new Juke.Target({
  dependsOn: [BunTarget],
  inputs: [
    'tgui/packages/tgfont/**/*.+(js|ts|svg)',
    'tgui/packages/tgfont/package.json',
  ],
  outputs: [
    'tgui/packages/tgfont/dist/tgfont.css',
    'tgui/packages/tgfont/dist/tgfont.woff2',
  ],
  executes: () => bun('./tgui/packages/tgfont', 'tgfont:build'),
});

export const TguiTarget = new Juke.Target({
  dependsOn: [BunTarget, BiomeInstallTarget],
  inputs: [
    'tgui/rspack.config.ts',
    'tgui/tsconfig.json',
    'tgui/package.json',
    'tgui/bun.lock',
    'tgui/packages/**/*.+(js|cjs|ts|tsx|jsx|scss|css|svg|png|jpg|json)',
  ],
  outputs: [
    'tgui/public/tgui.bundle.css',
    'tgui/public/tgui.bundle.js',
    'tgui/public/tgui-panel.bundle.css',
    'tgui/public/tgui-panel.bundle.js',
    'tgui/public/tgui-say.bundle.css',
    'tgui/public/tgui-say.bundle.js',
    'tgui/public/tgui-chat-dark.bundle.css',
    'tgui/public/tgui-chat-dark.bundle.js',
    'tgui/public/tgui-escape-menu.bundle.css',
    'tgui/public/tgui-escape-menu.bundle.js',
  ],
  executes: () => bun('./tgui', 'tgui:build'),
});

export const TguiTscTarget = new Juke.Target({
  dependsOn: [BunTarget],
  executes: () => bun('./tgui', 'tgui:tsc'),
});

export const TguiTestTarget = new Juke.Target({
  parameters: [CiParameter],
  dependsOn: [BunTarget],
  executes: () => bun('./tgui', 'tgui:test'),
});

export const BiomeCheckTarget = new Juke.Target({
  dependsOn: [BunTarget, BiomeInstallTarget],
  executes: () => bun('.', 'tgui:lint'),
});

export const TguiLintTarget = new Juke.Target({
  dependsOn: [BunTarget, BiomeCheckTarget, TguiTscTarget],
});

export const TguiDevTarget = new Juke.Target({
  dependsOn: [BunTarget],
  executes: ({ args }) => bun('./tgui', 'tgui:dev', ...args),
});

export const TguiPreviewTarget = new Juke.Target({
  dependsOn: [BunTarget, TgFontTarget],
  executes: ({ args }) => bun('./tgui', 'tgui:preview', ...args),
});

export const TguiAnalyzeTarget = new Juke.Target({
  dependsOn: [BunTarget],
  executes: () => bun('./tgui', 'tgui:analyze'),
});

export const TestTarget = new Juke.Target({
  dependsOn: [DmTestTarget, TguiTestTarget],
});

export const LintTarget = new Juke.Target({
  dependsOn: [TguiLintTarget],
});

export const BuildTarget = new Juke.Target({
  dependsOn: [TguiTarget, TgFontTarget, DmTarget],
});

export const ServerTarget = new Juke.Target({
  parameters: [DmVersionParameter, PortParameter],
  dependsOn: [BuildTarget],
  executes: async ({ get }) => {
    const port = get(PortParameter) || '1337';
    const options = {
      dmbFile: `${DME_NAME}.dmb`,
      namedDmVersion: get(DmVersionParameter),
    };
    await DreamDaemon(options, port, '-trusted');
  },
});

export const AllTarget = new Juke.Target({
  dependsOn: [TestTarget, LintTarget, BuildTarget],
});

export const TguiCleanTarget = new Juke.Target({
  executes: async () => {
    Juke.rm('node_modules', { recursive: true });
    Juke.rm('tgui/public/.tmp', { recursive: true });
    Juke.rm('tgui/public/*.map');
    Juke.rm('tgui/public/*.{chunk,bundle,hot-update}.*');
    Juke.rm('tgui/packages/tgfont/dist', { recursive: true });
    Juke.rm('tgui/node_modules', { recursive: true });
    Juke.rm('tgui/packages/*/node_modules', { recursive: true });
  },
});

export const CleanTarget = new Juke.Target({
  dependsOn: [TguiCleanTarget],
  executes: async () => {
    Juke.rm('*.{dmb,rsc}');
    Juke.rm('_maps/templates.dm');
  },
});

/**
 * Removes more junk at the expense of much slower initial builds.
 */
export const CleanAllTarget = new Juke.Target({
  dependsOn: [CleanTarget],
  executes: async () => {
    Juke.logger.info('Cleaning up data/logs');
    Juke.rm('data/logs', { recursive: true });
  },
});

export const TgsTarget = new Juke.Target({
  dependsOn: [RuNamesMergeTarget, TguiTarget, TgFontTarget], // BANDASTATION EDIT: Merge ru_names
  executes: async () => {
    Juke.logger.info('Prepending TGS define');
    prependDefines('TGS');
  },
});

Juke.setup({ file: import.meta.url }).then((code) => {
  // We're using the currently available quirk in Juke Build, which
  // prevents it from exiting on Windows, to wait on errors.
  if (code !== 0 && process.argv.includes('--wait-on-error')) {
    Juke.logger.error('Please inspect the error and close the window.');
    return;
  }

  if (TGS_MODE) {
    // workaround for ESBuild process lingering
    // Once https://github.com/privatenumber/esbuild-loader/pull/354 is merged and updated to, this can be removed
    setTimeout(() => process.exit(code), 10000);
  } else {
    process.exit(code);
  }
});

export default TGS_MODE ? TgsTarget : BuildTarget;
