import type { KeyboardEvent, MouseEvent, PointerEvent } from "react";

export function itemsOf(menu: HTMLElement): HTMLElement[] {
  return [...menu.querySelectorAll<HTMLElement>('[role="menuitem"]')].filter(
    (item) => item.closest('[role="menu"]') === menu,
  );
}

export function isOwnKey(event: KeyboardEvent<HTMLElement>): boolean {
  return (
    event.target instanceof Element &&
    event.target.closest('[role="menu"]') === event.currentTarget
  );
}

export function moveFocus(event: KeyboardEvent<HTMLElement>): void {
  const items = itemsOf(event.currentTarget);
  const index = items.findIndex((item) => item === event.target);
  const targets: Record<string, number> = {
    ArrowDown: (index + 1) % items.length,
    ArrowUp: index > 0 ? index - 1 : items.length - 1,
    Home: 0,
    End: items.length - 1,
  };
  const target = targets[event.key];
  if (target !== undefined) {
    event.preventDefault();
    items[target]?.focus();
  }
}

export function isPointerClick(event: MouseEvent): boolean {
  return event.detail > 0;
}

export function focusOnHover(event: PointerEvent<HTMLElement>): void {
  if (document.activeElement !== event.currentTarget) {
    event.currentTarget.focus();
  }
}

export function unfocusOnLeave(event: PointerEvent<HTMLElement>): void {
  if (document.activeElement === event.currentTarget) {
    event.currentTarget.closest<HTMLElement>('[role="menu"]')?.focus();
  }
}
