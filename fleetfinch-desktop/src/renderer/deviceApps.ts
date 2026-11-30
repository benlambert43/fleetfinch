import { useSyncExternalStore } from "react";

import {
  type DeviceInventory,
  type DevicePackageInstall,
  type DevicePackageRemoval,
  installSummary,
  type OwnAppId,
} from "@/deviceApps.ts";

export interface DeviceNotice {
  tone: "status" | "alert";
  text: string;
  output: string;
}

export interface DeviceAppsState {
  inventory: DeviceInventory | null;
  loading: boolean;
  problem: string | null;
  busy: boolean;
  notice: DeviceNotice | null;
}

const idle: DeviceAppsState = {
  inventory: null,
  loading: false,
  problem: null,
  busy: false,
  notice: null,
};

const states = new Map<string, DeviceAppsState>();
const queued = new Set<string>();
const listeners = new Set<() => void>();

function subscribe(listener: () => void): () => void {
  listeners.add(listener);
  return () => {
    listeners.delete(listener);
  };
}

function stateOf(address: string): DeviceAppsState {
  return states.get(address) ?? idle;
}

function change(address: string, next: Partial<DeviceAppsState>): void {
  states.set(address, { ...stateOf(address), ...next });
  for (const listener of listeners) {
    listener();
  }
}

function errorMessage(error: unknown): string {
  return error instanceof Error ? error.message : String(error);
}

function sentence(...parts: (string | null)[]): string {
  return parts.filter((part) => part !== null).join(" ");
}

function installNotice(result: DevicePackageInstall): DeviceNotice | null {
  switch (result.state) {
    case "installed":
      return {
        tone: "status",
        text: sentence(`${installSummary(result)}.`, result.warning),
        output: "",
      };
    case "canceled":
      return null;
    case "failed":
      return { tone: "alert", text: result.message, output: result.output };
  }
}

function removalNotice(result: DevicePackageRemoval): DeviceNotice {
  return result.state === "removed"
    ? {
        tone: "status",
        text: sentence(`Removed ${result.name}.`, result.warning),
        output: "",
      }
    : { tone: "alert", text: result.message, output: result.output };
}

export function useDeviceApps(address: string): DeviceAppsState {
  return useSyncExternalStore(subscribe, () => stateOf(address));
}

export function loadDeviceApps(address: string, shown = false): void {
  if (stateOf(address).loading) {
    queued.add(address);
    return;
  }
  change(address, { loading: true });
  const settle = (next: Partial<DeviceAppsState>) => {
    change(address, { loading: false, ...next });
    if (queued.delete(address)) {
      loadDeviceApps(address);
    }
  };
  (shown
    ? window.bridge.refreshDeviceApps(address)
    : window.bridge.getDeviceApps(address)
  ).then(
    (result) => {
      settle(
        result.state === "listed"
          ? { problem: null, inventory: result.inventory }
          : { problem: result.message },
      );
    },
    (error: unknown) => {
      settle({ problem: errorMessage(error) });
    },
  );
}

export function ensureDeviceApps(address: string): void {
  const { inventory, loading } = stateOf(address);
  if (inventory === null && !loading) {
    loadDeviceApps(address);
  }
}

export function installOnDevice(
  address: string,
  expected: string | null,
): Promise<void> {
  return runInstall(address, () =>
    window.bridge.installDevicePackage(address, expected),
  );
}

export function installOwnAppOnDevice(
  address: string,
  id: OwnAppId,
): Promise<void> {
  return runInstall(address, () => window.bridge.installOwnApp(address, id));
}

async function runInstall(
  address: string,
  start: () => Promise<DevicePackageInstall>,
): Promise<void> {
  if (stateOf(address).busy) {
    return;
  }
  change(address, { busy: true, notice: null });
  const result = await start().catch(
    (error: unknown): DevicePackageInstall => ({
      state: "failed",
      message: errorMessage(error),
      output: "",
    }),
  );
  change(address, { busy: false, notice: installNotice(result) });
  if (result.state !== "canceled") {
    loadDeviceApps(address);
  }
}

export async function removeFromDevice(
  address: string,
  id: string,
): Promise<void> {
  if (stateOf(address).busy) {
    return;
  }
  change(address, { busy: true, notice: null });
  const result = await window.bridge
    .removeDevicePackage(address, id)
    .catch((error: unknown): DevicePackageRemoval => ({
      state: "failed",
      message: errorMessage(error),
      output: "",
    }));
  change(address, { busy: false, notice: removalNotice(result) });
  loadDeviceApps(address);
}
