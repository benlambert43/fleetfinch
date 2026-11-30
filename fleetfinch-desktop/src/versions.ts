const digit = /^\d$/;
const letter = /^[A-Za-z]$/;
const versionParts = /^(?:(\d+):)?(.*?)(?:-([^-]*))?$/;

function isDigit(character: string | undefined): boolean {
  return character !== undefined && digit.test(character);
}

function weight(character: string | undefined): number {
  if (character === undefined || isDigit(character)) {
    return 0;
  }
  if (character === "~") {
    return -1;
  }
  const code = character.charCodeAt(0);
  return letter.test(character) ? code : code + 256;
}

function comparePart(first: string, second: string): number {
  let left = 0;
  let right = 0;
  while (left < first.length || right < second.length) {
    while (
      (left < first.length && !isDigit(first[left])) ||
      (right < second.length && !isDigit(second[right]))
    ) {
      const difference = weight(first[left]) - weight(second[right]);
      if (difference !== 0) {
        return difference;
      }
      left += 1;
      right += 1;
    }
    while (first[left] === "0") {
      left += 1;
    }
    while (second[right] === "0") {
      right += 1;
    }
    let difference = 0;
    while (isDigit(first[left]) && isDigit(second[right])) {
      if (difference === 0) {
        difference = first.charCodeAt(left) - second.charCodeAt(right);
      }
      left += 1;
      right += 1;
    }
    if (isDigit(first[left])) {
      return 1;
    }
    if (isDigit(second[right])) {
      return -1;
    }
    if (difference !== 0) {
      return difference;
    }
  }
  return 0;
}

function parts(version: string): [number, string, string] {
  const [, epoch = "0", upstream = "", revision = ""] =
    versionParts.exec(version.trim()) ?? [];
  return [Number(epoch), upstream, revision];
}

export function compareVersions(first: string, second: string): number {
  const [firstEpoch, firstUpstream, firstRevision] = parts(first);
  const [secondEpoch, secondUpstream, secondRevision] = parts(second);
  if (firstEpoch !== secondEpoch) {
    return firstEpoch - secondEpoch;
  }
  return (
    comparePart(firstUpstream, secondUpstream) ||
    comparePart(firstRevision, secondRevision)
  );
}
