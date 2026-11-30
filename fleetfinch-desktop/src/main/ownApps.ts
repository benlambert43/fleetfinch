import { readdir, stat } from "node:fs/promises";
import path from "node:path";

import { app } from "electron";

import {
  type OwnAppBuild,
  ownAppIds,
  type OwnAppId,
  ownAppNames,
} from "@/deviceApps.ts";

const debSuffix = ".deb";

const sources: Record<OwnAppId, { folder: string; script: string }> = {
  "com.fleetfinch.logs": { folder: "fleetfinch-logs", script: "build:logs" },
  "com.fleetfinch.app": { folder: "fleetfinch-app", script: "build:app" },
};

export type OwnAppLookup =
  | { state: "built"; file: string; version: string }
  | { state: "failed"; message: string };

interface Build {
  file: string;
  version: string;
  time: number;
}

function packagesFolder(id: OwnAppId): string {
  return path.join(
    path.dirname(app.getAppPath()),
    sources[id].folder,
    "packages",
  );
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

export async function readOwnAppBuilds(): Promise<OwnAppBuild[]> {
  return Promise.all(
    ownAppIds.map(async (id): Promise<OwnAppBuild> => {
      if (app.isPackaged) {
        return { id, state: "unavailable" };
      }
      const build = await newestBuild(id);
      return build === null
        ? { id, state: "missing" }
        : { id, state: "built", version: build.version };
    }),
  );
}

export async function findOwnAppBuild(id: OwnAppId): Promise<OwnAppLookup> {
  const name = ownAppNames[id];
  if (app.isPackaged) {
    return {
      state: "failed",
      message: `The ${name} package is found only when FleetFinch Developer runs from its repository.`,
    };
  }
  const build = await newestBuild(id);
  return build === null
    ? {
        state: "failed",
        message: `${name} has not been built. Run npm run ${sources[id].script} in the repository, then try again.`,
      }
    : { state: "built", file: build.file, version: build.version };
}
