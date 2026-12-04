import { readdir, readFile, stat } from "node:fs/promises";
import path from "node:path";
import { stripVTControlCharacters } from "node:util";

import { app } from "electron";

import { areBuildToolsReady } from "@/buildTools.ts";
import {
  type OwnAppBuild,
  ownAppIds,
  type OwnAppId,
  ownAppNames,
} from "@/deviceApps.ts";
import { theosFolder } from "@/main/buildTools/paths.ts";
import {
  type ProcessResult,
  type Report,
  runProcess,
  StepError,
} from "@/main/buildTools/process.ts";
import { readBuildTools } from "@/main/buildTools/setup.ts";

const debSuffix = ".deb";
const makeFile = "/usr/bin/make";
const controlVersion = /^Version:[ \t]*(\S+)[ \t]*$/m;

const sources: Record<OwnAppId, string> = {
  "com.fleetfinch.logs": "fleetfinch-logs",
  "com.fleetfinch.app": "fleetfinch-app",
};

export type OwnAppLookup =
  | { state: "built"; file: string; version: string }
  | { state: "missing" }
  | { state: "failed"; message: string };

interface Build {
  file: string;
  version: string;
  time: number;
}

const building = new Map<OwnAppId, Promise<ProcessResult>>();

function sourceFolder(id: OwnAppId): string {
  return path.join(path.dirname(app.getAppPath()), sources[id]);
}

function packagesFolder(id: OwnAppId): string {
  return path.join(sourceFolder(id), "packages");
}

function builtVersion(id: OwnAppId, name: string): string | null {
  const prefix = `${id}_`;
  if (!name.startsWith(prefix) || !name.endsWith(debSuffix)) {
    return null;
  }
  const [version = "", architecture = "", ...rest] = name
    .slice(prefix.length, -debSuffix.length)
    .split("_");
  return version !== "" && architecture !== "" && rest.length === 0
    ? version
    : null;
}

async function newestBuild(id: OwnAppId): Promise<Build | null> {
  const folder = packagesFolder(id);
  const names = await readdir(folder).catch((): string[] => []);
  let newest: Build | null = null;
  for (const name of names) {
    const version = builtVersion(id, name);
    if (version === null) {
      continue;
    }
    const file = path.join(folder, name);
    const info = await stat(file).catch(() => null);
    if (
      info?.isFile() === true &&
      (newest === null || info.mtimeMs > newest.time)
    ) {
      newest = { file, version, time: info.mtimeMs };
    }
  }
  return newest;
}

async function sourceVersion(id: OwnAppId): Promise<string | null> {
  const control = await readFile(
    path.join(sourceFolder(id), "control"),
    "utf8",
  ).catch(() => "");
  return controlVersion.exec(control)?.[1] ?? null;
}

export async function readOwnAppBuilds(): Promise<OwnAppBuild[]> {
  return Promise.all(
    ownAppIds.map(async (id): Promise<OwnAppBuild> => {
      if (app.isPackaged) {
        return { id, state: "unavailable" };
      }
      const build = await newestBuild(id);
      return build === null
        ? { id, state: "missing", version: await sourceVersion(id) }
        : { id, state: "built", version: build.version };
    }),
  );
}

export async function findOwnAppBuild(id: OwnAppId): Promise<OwnAppLookup> {
  if (app.isPackaged) {
    return {
      state: "failed",
      message: `The ${ownAppNames[id]} package is found only when FleetFinch Developer runs from its repository.`,
    };
  }
  const build = await newestBuild(id);
  return build === null
    ? { state: "missing" }
    : { state: "built", file: build.file, version: build.version };
}

function runBuild(id: OwnAppId, report: Report): Promise<ProcessResult> {
  const name = ownAppNames[id];
  const running = building.get(id);
  if (running !== undefined) {
    report.progress(`Waiting for the ${name} build that is already running`);
    return running;
  }
  report.progress(`Building ${name} in ${sources[id]}`);
  const started = runProcess(makeFile, ["-C", sourceFolder(id), "package"], {
    env: { ...process.env, THEOS: theosFolder() },
    log: report.log,
  }).finally(() => {
    building.delete(id);
  });
  building.set(id, started);
  return started;
}

export async function buildOwnApp(
  id: OwnAppId,
  report: Report,
): Promise<{ file: string; version: string }> {
  const name = ownAppNames[id];
  report.progress("Checking the build tools");
  if (!areBuildToolsReady(await readBuildTools())) {
    throw new StepError(
      `Building ${name} needs the build tools, which are not set up. Set them up from Computer Info on the Home page, then try again.`,
    );
  }
  const { code, output: printed } = await runBuild(id, report);
  const output = stripVTControlCharacters(printed);
  if (code !== 0) {
    throw new StepError(`${name} could not be built.`, output);
  }
  const build = await newestBuild(id);
  if (build === null) {
    throw new StepError(
      `The ${name} build finished without a package in ${sources[id]}/packages.`,
      output,
    );
  }
  report.progress(`Built ${path.basename(build.file)}`);
  return { file: build.file, version: build.version };
}
