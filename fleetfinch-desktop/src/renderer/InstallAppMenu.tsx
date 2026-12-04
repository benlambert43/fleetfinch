import { ChevronDownIcon } from "@heroicons/react/20/solid";
import { ArrowDownTrayIcon } from "@heroicons/react/24/outline";
import {
  type KeyboardEvent,
  type ToggleEvent,
  useId,
  useRef,
  useState,
} from "react";

import {
  type DevicePackage,
  type OwnAppBuild,
  ownAppIds,
  type OwnAppId,
  ownAppNames,
} from "@/deviceApps.ts";
import {
  installOnDevice,
  installOwnAppOnDevice,
} from "@/renderer/deviceApps.ts";
import {
  focusOnHover,
  isOwnKey,
  isPointerClick,
  itemsOf,
  moveFocus,
  unfocusOnLeave,
} from "@/renderer/menuFocus.ts";
import { primaryButton } from "@/renderer/Panel.tsx";
import { compareVersions } from "@/versions.ts";

const menuItem = `flex w-full items-center justify-between gap-8 rounded-md
  px-2.5 py-1.5 text-left text-body outline-none focus:bg-menu-border/50
  aria-disabled:text-menu-muted`;

function versionChange(version: string, installed: string | null): string {
  if (installed === null) {
    return `install ${version}`;
  }
  const order = compareVersions(version, installed);
  if (order === 0) {
    return `reinstall ${version}`;
  }
  return order > 0 ? `update to ${version}` : `downgrade to ${version}`;
}

function buildAction(
  build: OwnAppBuild | undefined,
  installed: string | null | undefined,
): string {
  if (build === undefined) {
    return "";
  }
  switch (build.state) {
    case "unavailable":
      return "Not available";
    case "missing":
      return build.version === null
        ? "Build and install"
        : `Build and ${versionChange(build.version, installed ?? null)}`;
    case "built": {
      if (installed === undefined) {
        return build.version;
      }
      const change = versionChange(build.version, installed);
      return `${change.charAt(0).toUpperCase()}${change.slice(1)}`;
    }
  }
}

export function InstallAppMenu({
  address,
  busy,
  packages,
}: {
  address: string;
  busy: boolean;
  packages: readonly DevicePackage[] | null;
}) {
  const menuId = useId();
  const buttonRef = useRef<HTMLButtonElement>(null);
  const menuRef = useRef<HTMLDivElement>(null);
  const [builds, setBuilds] = useState<OwnAppBuild[] | null>(null);

  function open(focusFirstItem: boolean) {
    const menu = menuRef.current;
    const button = buttonRef.current;
    if (!menu || !button || menu.matches(":popover-open")) {
      return;
    }
    menu.showPopover({ source: button });
    if (focusFirstItem) {
      itemsOf(menu)[0]?.focus();
    } else {
      menu.focus();
    }
  }

  function toggle(focusFirstItem: boolean) {
    if (menuRef.current?.matches(":popover-open") === true) {
      menuRef.current.hidePopover();
    } else {
      open(focusFirstItem);
    }
  }

  function readBuilds(event: ToggleEvent<HTMLDivElement>) {
    if (event.target === event.currentTarget && event.newState === "open") {
      window.bridge.getOwnAppBuilds().then(setBuilds, () => {
        setBuilds(null);
      });
    }
  }

  function installed(id: OwnAppId): string | null | undefined {
    return packages === null
      ? undefined
      : (packages.find((target) => target.id === id)?.version ?? null);
  }

  function choose(start: () => Promise<void>) {
    menuRef.current?.hidePopover();
    void start();
  }

  function onKeyDown(event: KeyboardEvent<HTMLDivElement>) {
    if (event.key === "Tab") {
      event.preventDefault();
      event.currentTarget.hidePopover();
    } else if (isOwnKey(event)) {
      moveFocus(event);
    }
  }

  return (
    <>
      <button
        ref={buttonRef}
        type="button"
        disabled={busy}
        aria-haspopup="menu"
        popoverTarget={menuId}
        onClick={(event) => {
          event.preventDefault();
          toggle(!isPointerClick(event));
        }}
        onKeyDown={(event) => {
          if (event.key === "ArrowDown") {
            event.preventDefault();
            open(true);
          }
        }}
        className={`flex items-center gap-1.5 ${primaryButton}`}
      >
        <ArrowDownTrayIcon
          aria-hidden="true"
          className="size-4.5"
          strokeWidth={2}
        />
        Install App
        <ChevronDownIcon aria-hidden="true" className="-mr-1 size-4.5" />
      </button>
      <div
        ref={menuRef}
        id={menuId}
        popover="auto"
        role="menu"
        aria-label="Install App"
        tabIndex={-1}
        onBeforeToggle={readBuilds}
        onKeyDown={onKeyDown}
        className="inset-auto mt-1 min-w-64 rounded-lg border border-menu-border
          bg-menu p-1 text-menu-foreground shadow-lg outline-none
          [position-area:bottom_span-left] [position-try-fallbacks:flip-block]"
      >
        {ownAppIds.map((id) => {
          const build = builds?.find((entry) => entry.id === id);
          const ready = build?.state !== "unavailable";
          return (
            <button
              key={id}
              type="button"
              role="menuitem"
              tabIndex={-1}
              aria-disabled={!ready}
              onClick={() => {
                if (ready) {
                  choose(() => installOwnAppOnDevice(address, id));
                }
              }}
              onPointerMove={focusOnHover}
              onPointerLeave={unfocusOnLeave}
              className={menuItem}
            >
              <span>{ownAppNames[id]}</span>
              <span className="text-subheadline text-menu-muted">
                {buildAction(build, installed(id))}
              </span>
            </button>
          );
        })}
        <div role="separator" className="my-1 border-t border-menu-border" />
        <button
          type="button"
          role="menuitem"
          tabIndex={-1}
          title="Choose a .deb package on this computer"
          onClick={() => {
            choose(() => installOnDevice(address, null));
          }}
          onPointerMove={focusOnHover}
          onPointerLeave={unfocusOnLeave}
          className={menuItem}
        >
          Other…
        </button>
      </div>
    </>
  );
}
