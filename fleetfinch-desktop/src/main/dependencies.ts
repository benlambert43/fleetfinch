import { compareVersions } from "@/versions.ts";

export interface InstalledPackage {
  id: string;
  version: string;
  provides: string;
}

interface Requirement {
  name: string;
  relation: string | null;
  version: string | null;
}

const requirement =
  /^([^\s(:]+)(?::[^\s(]+)?\s*(?:\(\s*(<<|<=|=|>=|>>|<|>)\s*([^\s)]+)\s*\))?/;

const relations: Record<string, (order: number) => boolean> = {
  "<<": (order) => order < 0,
  "<=": (order) => order <= 0,
  "<": (order) => order <= 0,
  "=": (order) => order === 0,
  ">=": (order) => order >= 0,
  ">": (order) => order >= 0,
  ">>": (order) => order > 0,
};

function parseRequirement(text: string): Requirement | null {
  const [, name, relation, version] = requirement.exec(text.trim()) ?? [];
  return name === undefined
    ? null
    : { name, relation: relation ?? null, version: version ?? null };
}

function holds(
  { relation, version }: Requirement,
  installed: string | null,
): boolean {
  if (relation === null || version === null) {
    return true;
  }
  return (
    installed !== null &&
    relations[relation]?.(compareVersions(installed, version)) === true
  );
}

function satisfied(
  wanted: Requirement,
  installed: readonly InstalledPackage[],
): boolean {
  return installed.some(
    ({ id, version, provides }) =>
      (id === wanted.name && holds(wanted, version)) ||
      provides.split(",").some((entry) => {
        const provided = parseRequirement(entry);
        return (
          provided?.name === wanted.name && holds(wanted, provided.version)
        );
      }),
  );
}

export function unmetDependencies(
  depends: readonly string[],
  installed: readonly InstalledPackage[],
): string[] {
  return depends
    .flatMap((field) => field.split(","))
    .map((clause) => clause.trim())
    .filter(
      (clause) =>
        clause !== "" &&
        !clause.split("|").some((alternative) => {
          const wanted = parseRequirement(alternative);
          return wanted !== null && satisfied(wanted, installed);
        }),
    );
}
