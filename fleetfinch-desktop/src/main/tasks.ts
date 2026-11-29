import { BrowserWindow } from "electron";

import type { LogEntry } from "@/logs.ts";
import type { Log } from "@/main/buildTools/process.ts";
import { marker } from "@/main/deviceInventory.ts";
import { openLogGroup } from "@/main/logs.ts";
import {
  type TaskEvent,
  taskChannel,
  type TaskStepInfo,
  type TaskTarget,
} from "@/tasks.ts";

const fractionStep = 0.01;

export interface ActivityTask<Step extends string> {
  step: (step: Step, message: string, fraction?: number | null) => void;
  log: (entry: LogEntry) => void;
  device: (
    command: string | readonly string[],
    onMarker?: (text: string) => void,
  ) => Log;
  finish: (state: "done" | "failed", outcome: string) => void;
}

function send(event: TaskEvent): void {
  for (const window of BrowserWindow.getAllWindows()) {
    if (!window.isDestroyed()) {
      window.webContents.send(taskChannel, event);
    }
  }
}

export function openTask<Step extends string>(
  task: string,
  title: string,
  steps: readonly (TaskStepInfo & { id: Step })[],
  detail: string | null = null,
): ActivityTask<Step> {
  const group = openLogGroup("computer", title, detail);
  let current: Step | null = null;
  let lastMessage: string | null = null;
  let lastFraction: number | null = null;
  const show = ({ kind, text }: LogEntry, target: TaskTarget) => {
    if (kind !== "step" && kind !== "warning") {
      send({ task, type: "log", kind, text, target });
    }
  };
  const log = (entry: LogEntry) => {
    group.log(entry);
    show(entry, "computer");
  };
  send({
    task,
    type: "started",
    title,
    steps: steps.map(({ id, label }) => ({ id, label })),
  });
  return {
    step: (step, message, fraction = null) => {
      if (step !== current) {
        current = step;
        group.log({
          kind: "step",
          text: steps.find(({ id }) => id === step)?.label ?? step,
        });
      }
      const fresh = message !== lastMessage;
      if (fresh) {
        lastMessage = message;
        log({ kind: "message", text: message });
      }
      if (
        fresh ||
        fraction === null ||
        lastFraction === null ||
        fraction === 1 ||
        fraction - lastFraction >= fractionStep
      ) {
        lastFraction = fraction;
        send({ task, type: "progress", step, message, fraction });
      }
    },
    log,
    device: (command, onMarker) => (line) => {
      if (line.kind === "output" && line.text.startsWith(`${marker} `)) {
        onMarker?.(line.text.slice(marker.length + 1));
        return;
      }
      group.log(line);
      if (line.kind !== "command") {
        show(line, "device");
        return;
      }
      for (const text of [command].flat()) {
        show({ kind: "command", text }, "device");
      }
    },
    finish: (state, outcome) => {
      log({ kind: state === "failed" ? "error" : "message", text: outcome });
      group.finish(state, outcome);
      send({ task, type: "finished", state, message: outcome });
    },
  };
}
