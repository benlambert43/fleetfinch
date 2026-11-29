import { readFile, writeFile } from "node:fs/promises";
import path from "node:path";

import { app } from "electron";
import { z } from "zod";

import {
  type Device,
  type DeviceConnection,
  type DeviceField,
  type DeviceLogin,
  type DeviceRemoval,
  deviceSummary,
  withDevice,
} from "@/devices.ts";
import {
  commandText,
  lastLines,
  type ProcessResult,
  StepError,
} from "@/main/buildTools/process.ts";
import {
  forgetHostKey,
  hasSsh,
  passwordPromptText,
  publicKey,
  readKeys,
  runAsRoot,
  runWithPassword,
  sshFailedCode,
  withPriority,
} from "@/main/ssh.ts";
import { type ActivityTask, openTask } from "@/main/tasks.ts";

const authorizedKeys = ".ssh/authorized_keys";
const savedMarker = "key=saved";
const savedLine = /^key=saved$/m;
const removedMarker = "key=removed";
const removedLine = /^key=removed$/m;
const keptKeys = ".ssh/authorized_keys.fleetfinch";
export const noSsh =
  "SSH is not installed. Set Up Build Tools in Computer Info installs it.";
const versionFile = "/System/Library/CoreServices/SystemVersion.plist";
const testCommand = `echo "name=$(uname -n)"; echo "model=$(uname -m)"; cat ${versionFile}`;
const nameLine = /^name=(.*)$/m;
const modelLine = /^model=(.*)$/m;
const versionKey = /<key>ProductVersion<\/key>\s*<string>([^<]*)<\/string>/;
const unreachable =
  /timed out|No route to host|Network is unreachable|Host is down|Could not resolve/i;

const addressSchema = z.union([z.ipv4(), z.ipv6()]);

const addSteps = [
  { id: "password", label: "Sign in with the root password" },
  { id: "key", label: "Sign in with this computer's key" },
] as const;

const removeSteps = [
  { id: "revoke", label: "Remove this computer's keys from the device" },
] as const;

export const devicesSchema = z.array(
  z.strictObject({
    address: z.string(),
    name: z.string().nullable(),
    model: z.string().nullable(),
    version: z.string().nullable(),
  }),
);

function devicesFile(): string {
  return path.join(app.getPath("userData"), "devices.json");
}

export async function readDevices(): Promise<Device[]> {
  const saved: unknown = await readFile(devicesFile(), "utf8")
    .then((text): unknown => JSON.parse(text))
    .catch(() => null);
  const parsed = devicesSchema.safeParse(saved);
  return parsed.success ? parsed.data : [];
}

export async function savedDevice(address: string): Promise<Device | null> {
  const devices = await readDevices();
  return devices.find((device) => device.address === address) ?? null;
}

async function writeDevices(devices: readonly Device[]): Promise<void> {
  await writeFile(devicesFile(), `${JSON.stringify(devices, null, 2)}\n`);
}

export async function mergeDevices(
  restored: readonly Device[],
): Promise<{ added: number; devices: Device[] }> {
  const current = await readDevices();
  const added = restored.filter(
    (device) => !current.some((saved) => saved.address === device.address),
  );
  const devices = [...current, ...added];
  await writeDevices(devices);
  return { added: added.length, devices };
}

type DeviceFailure = Extract<DeviceConnection, { state: "failed" }>;

function failed(field: DeviceField | null, message: string): DeviceFailure {
  return { state: "failed", field, message };
}

export function sshFailed({ code }: ProcessResult): boolean {
  return code === null || code === sshFailedCode;
}

function installKeyCommand(key: string): string {
  return [
    "cd",
    "mkdir -p .ssh",
    "chmod 700 .ssh",
    `touch ${authorizedKeys}`,
    `chmod 600 ${authorizedKeys}`,
    `{ ${commandText("grep", ["-qxF", key, authorizedKeys])} || ${commandText("printf", [String.raw`\n%s\n`, key])} >> ${authorizedKeys}; }`,
    `echo ${savedMarker}`,
  ].join(" && ");
}

function revokeKeysCommand(publicKeys: readonly string[]): string {
  const blobs = publicKeys.flatMap((key) => ["-e", key.split(" ")[1] ?? key]);
  return [
    "cd",
    `touch ${authorizedKeys}`,
    `{ ${commandText("grep", ["-vF", ...blobs, authorizedKeys])} > ${keptKeys}; [ $? -le 1 ]; }`,
    `mv ${keptKeys} ${authorizedKeys}`,
    `chmod 600 ${authorizedKeys}`,
    `echo ${removedMarker}`,
  ].join(" && ");
}

function found(pattern: RegExp, output: string): string | null {
  const text = pattern.exec(output)?.[1]?.trim() ?? "";
  return text === "" ? null : text;
}

export function connectionFailure(
  address: string,
  { code, output }: ProcessResult,
): DeviceFailure {
  if (code === null) {
    return failed(null, "The device stopped responding.");
  }
  if (output.includes("Permission denied")) {
    return output.includes(passwordPromptText)
      ? failed("password", "That root password did not work.")
      : failed(null, "The device does not let root sign in with a password.");
  }
  if (output.includes("Connection refused")) {
    return failed(
      "address",
      "The device refused the connection. Check that OpenSSH is installed on it.",
    );
  }
  if (unreachable.test(output)) {
    return failed(
      "address",
      `Could not reach ${address}. Check the address and that the device is on the same network.`,
    );
  }
  const detail = lastLines(output, 1);
  return failed(
    null,
    detail === ""
      ? `Could not connect to ${address}.`
      : `Could not connect to ${address}: ${detail}`,
  );
}

async function connect(
  address: string,
  password: string,
  task: ActivityTask<(typeof addSteps)[number]["id"]>,
): Promise<DeviceConnection> {
  task.step("password", `Signing in to ${address} with the root password`);
  const key = await publicKey(task.log);
  await forgetHostKey(address);
  const install = installKeyCommand(key);
  const signIn = await runWithPassword(
    address,
    password,
    install,
    task.device(install),
  );
  if (!savedLine.test(signIn.output)) {
    return sshFailed(signIn)
      ? connectionFailure(address, signIn)
      : failed(null, "Signed in, but could not save this computer's key.");
  }

  task.step("key", `Signing in to ${address} with this computer's key`);
  const test = await runAsRoot(address, testCommand, task.device(testCommand));
  if (!nameLine.test(test.output)) {
    if (!sshFailed(test)) {
      return failed(null, "Signed in, but the test command did not run.");
    }
    return test.output.includes("Permission denied")
      ? failed(null, "The device did not accept this computer's key.")
      : connectionFailure(address, test);
  }

  const device: Device = {
    address,
    name: found(nameLine, test.output),
    model: found(modelLine, test.output),
    version: found(versionKey, test.output),
  };
  await writeDevices(withDevice(await readDevices(), device));
  return { state: "connected", device };
}

export async function addDevice({
  address,
  password,
}: DeviceLogin): Promise<DeviceConnection> {
  const parsed = addressSchema.safeParse(address.trim());
  if (!parsed.success) {
    return failed("address", "Enter an IP address, such as 192.168.1.20.");
  }
  if (!(await hasSsh())) {
    return failed(null, noSsh);
  }
  const task = openTask(
    `add-device-${parsed.data}`,
    `Add device ${parsed.data}`,
    addSteps,
  );
  try {
    const result = await withPriority(() =>
      connect(parsed.data, password, task),
    );
    if (result.state === "connected") {
      task.finish("done", `Added ${deviceSummary(result.device)}`);
    } else {
      task.finish("failed", result.message);
    }
    return result;
  } catch (error) {
    const message = error instanceof Error ? error.message : String(error);
    task.finish("failed", message);
    if (error instanceof StepError) {
      return failed(null, message);
    }
    throw error;
  }
}

function revokeProblem(address: string, result: ProcessResult): string | null {
  if (removedLine.test(result.output)) {
    return null;
  }
  if (!sshFailed(result)) {
    return "Could not remove this computer's key from the device.";
  }
  return result.output.includes("Permission denied")
    ? null
    : connectionFailure(address, result).message;
}

async function revokeKeys(address: string): Promise<string | null> {
  const keys = await readKeys();
  if (keys.length === 0) {
    return null;
  }
  if (!(await hasSsh())) {
    return noSsh;
  }
  const task = openTask(
    `remove-device-${address}`,
    `Remove device ${address}`,
    removeSteps,
  );
  task.step("revoke", `Taking this computer's keys off ${address}`);
  const command = revokeKeysCommand(keys.map(({ publicKey }) => publicKey));
  try {
    const result = await withPriority(() =>
      runAsRoot(address, command, task.device(command)),
    );
    const problem = revokeProblem(address, result);
    if (problem === null) {
      task.finish("done", `Took this computer's keys off ${address}`);
    } else {
      task.finish("failed", problem);
    }
    return problem;
  } catch (error) {
    const message = error instanceof Error ? error.message : String(error);
    task.finish("failed", message);
    return message;
  }
}

export async function removeDevice(
  address: string,
  revoke: boolean,
): Promise<DeviceRemoval> {
  if (revoke) {
    const problem = await revokeKeys(address);
    if (problem !== null) {
      return { state: "failed", message: problem };
    }
  }
  const devices = (await readDevices()).filter(
    (device) => device.address !== address,
  );
  await writeDevices(devices);
  await forgetHostKey(address);
  return { state: "removed", devices };
}
