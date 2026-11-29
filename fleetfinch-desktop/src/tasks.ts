export const taskChannel = "task";

export type TaskLogKind = "message" | "command" | "output" | "error";

export type TaskTarget = "computer" | "device";

export interface TaskStepInfo {
  id: string;
  label: string;
}

export type TaskEvent =
  | {
      task: string;
      type: "started";
      title: string;
      steps: TaskStepInfo[];
    }
  | {
      task: string;
      type: "progress";
      step: string;
      message: string;
      fraction: number | null;
    }
  | {
      task: string;
      type: "log";
      kind: TaskLogKind;
      text: string;
      target: TaskTarget;
    }
  | {
      task: string;
      type: "finished";
      state: "done" | "failed";
      message: string;
    };
