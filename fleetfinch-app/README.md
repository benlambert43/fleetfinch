This is the main application for Fleet Finch that will be installed on the iOS device.

It will contain:

- A cleanup utility designed to remove as many stock apps and stock services as possible.
- A patch utility designed to lift and replace the dependencies on the stock system and cydia tooling into this application, then track and update them here in the fleetfinch app.
- A cleanup utility to remove the Cydia app and remove software components related to Cydia.
- A patcher utility to update as much software on the device as possible, including certificate updates and Safari patches.
- An app store where users can download apps, software tools and extensions
- Additional settings that the stock settings app doesn't have

## Building

Fleet Finch is built with Theos from `~/.fleetfinch/theos`, the same way as [Finch Logs](../fleetfinch-logs/README.md), with `TARGET = iphone:clang:9.3:9.0` and `ARCHS = armv7`. From the repository root, `npm run build:app` runs `make package` here and writes `packages/com.fleetfinch.app_<version>_iphoneos-arm.deb`. Install it with `dpkg -i` on the device, then run `uicache` the first time, or whenever `Info.plist` changes, so the Home screen shows the icon.

The app's bundle identifier is `com.fleetfinch.app`, its executable is `FleetFinch`, and the Home screen shows it as Fleet Finch.

The package also installs a root helper, `/usr/bin/fleetfinch`, built from `tool`, and two launch services that run it: `com.fleetfinch.app.helper`, which does what the app asks for, and `com.fleetfinch.app.reach`, which keeps the device reachable while it sleeps. `shared` holds what the app and the helper both use.

The files of the upgrades the app carries are checked in, so the package builds without anything else. `recipes` holds what makes them, and `npm run build:patches` runs it: see Recipes under Patches.

## Screens

The app opens on a tab bar with four screens. Run Onboarding, Stock Apps and Services, Cydia and the chart behind Apply patches under Utilities are real; every other feature is a placeholder for now: its row opens a page that says it is coming soon.

| Tab       | Source                        | What it will hold                                                                                                                                                                                                                                                                                                                                                                                                                        |
| --------- | ----------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Home      | `app/FFHomeController.m`      | The device's name, model and iOS version, which are real                                                                                                                                                                                                                                                                                                                                                                                 |
| Utilities | `app/FFUtilitiesController.m` | A summary of what Fleet Finch has removed, patched and installed on this device and what is left to do, of which the stock apps and services, Cydia and Patches lines are real, then the stock apps and services cleanup and the Cydia removal, which are real too. Last comes Patches with one row, Apply patches, which opens the upgrades that come with the app and charts of what they replace. Its button installs the 26 upgrades |
| Apps      | `app/FFAppsController.m`      | The app store: Apps, Tools and Extensions, each to download and install on this device, and Installed, what has been installed from Fleet Finch with its updates                                                                                                                                                                                                                                                                         |
| Settings  | `app/FFSettingsController.m`  | More Settings, for the settings of this device that the stock Settings app does not have, and the app's version and build, which are real                                                                                                                                                                                                                                                                                                |

Every screen is a grouped list built by `app/FFListController.m`: a screen returns its sections from `buildSections`, each with a header, rows and a footer. A footer holds only what the state of the device or the last run says, such as a warning, an error or the result of a run. What a screen means, and where its numbers come from, is written in this README rather than on the screen. A placeholder row, made with `placeholderWithTitle:`, opens `app/FFPlaceholderController.m`, a row with an `action` runs it when tapped, and a button row is drawn in the tint color, or in red when it removes something. Rows are one line each, title on the left and value on the right, so they keep their height at iPhone width on iOS 9. A long section can hand out its rows one at a time through `rowAt`, so a group of 2,198 things builds only the rows on screen. A section with `widths` is a chart: each of its rows gives `columns`, which `app/FFChartCell.m` draws side by side with text that wraps, and `narrowWidths` takes the place of `widths` where the chart has less than 500 points across. `app/FFTheme.m` holds the tint color and draws the tab icons.

### Loading and the progress strip

No page reads the file system when it opens. `app/FFStore.m` holds what the pages show: which listed things are installed, removed or not there, the space each takes, and what the helper last reported. It reads all of it on background queues and gives the main thread finished results, and a page draws what the store holds at that moment. A value that is not known yet reads Checking.

- The store checks both lists when the app starts, each time Utilities, Stock Apps and Services or Cydia has finished opening, when the app comes back to the foreground, and when the helper posts its notification. While the helper runs it reads only the helper's progress.
- Sizes are the slow part. They are measured only after a page that shows them has finished opening, the group on screen first, and they are kept: a later visit shows them at once. A size is measured again when its thing changes state, after every run of the helper, and for things still installed when the app comes back to the foreground.
- When the store changes, the page on screen fills in its rows in place as long as the list keeps its shape, so the table is not reloaded under a finger while values arrive. A page that is not on screen is redrawn when it comes back.

While the app checks, measures, or the helper removes or puts back, a strip above the tab bar says what is being done, over a progress bar: Checking what is installed, Measuring with the name of the group, or Removing 1600 of 4075. It shows on whichever page is open once the work has lasted 0.3 seconds, fills up when the work ends and then leaves. The strip is the navigation toolbar, so a list makes room for it, and a page that was scrolled to its end stays there.

Measured on an iPad 2 with the whole stock list and Cydia removed, as the time the app holds the main thread before a page moves:

| Page                                           | Before       | Now        |
| ---------------------------------------------- | ------------ | ---------- |
| Utilities, the first time after the app starts | 3.6 s        | 3 ms       |
| Utilities, every later time                    | 0.7 to 1.5 s | 1 ms       |
| Stock Apps and Services                        | 0.8 s        | 5 ms       |
| Back to Stock Apps and Services from a group   | 1.2 to 1.4 s | under 1 ms |
| Translations, a group of 2,198 things          | 0.8 s        | 2 ms       |
| Cydia                                          | 0.12 s       | 6 ms       |

On top of that comes what iOS takes to draw the first screen of rows: 0.06 seconds for a page with one row, 0.11 to 0.15 for a full one. The work itself did not get shorter, it moved: the first check after a start takes 1 to 3 seconds and measuring the 4,075 copies of the stock list about 15, both in the background with the strip showing.

The icon is the finch on its branch, from `assets/finch.png` at the top of the repository, on a white a shade warmer than pure white, `#FFFCF7`. The launch images show the same finch in the middle of the screen on the same white. [Artwork](../README.md#artwork) in the main README says how the files in `app/Resources` are made.

## Onboarding

Until onboarding is finished the rest of the app is out of reach. `app/FFOnboardingGate.m` puts one view over the whole of the tab bar controller, the tabs and the bars included, so nothing under it can be seen or touched. It has the title Onboarding, a line each for the stock apps and services, Cydia and the patches with the values the Progress rows of Utilities show, and a blue Run Onboarding button. The button asks first, naming what will be done, and then runs the jobs one after another, each through a restart, with the device held on one page until the last restart has been checked.

### What a run does

The helper does the work (`tool/FFOnboarder.m`), so a run goes on whatever happens to the app. The app sends a request with the list `onboarding` and the verb `run`, and the helper:

1. Plans the steps: Remove stock apps and services, Remove Cydia and Install upgrades, in that order, each followed by Restart and check. A job with nothing left is shown as done (Nothing left to remove, or Every upgrade is installed) and gets no restart.
2. Runs each job the way its own button does (`FFRemove`, `FFRemoveCydia` and `FFInstallPatches`), so the refusals, the kept copies, the batch records and the log are the same.
3. Restarts the device after each job with `/sbin/reboot`, three seconds after the page has said Restarting.
4. At the next start, before anything else, takes the run over, opens Fleet Finch with the screen unlocked (which works only on a device without a passcode), and runs the usual check (see After a restart under Cleanup). When the check passes, the step is done and the next job starts. When it fails, the helper puts back what was on trial, as it always does, and the run stops there.
5. Stops at the first job that reports a problem, and shows that problem on the step.

The run's record is `/private/var/FleetFinch/onboarding.plist`: each step with its state and result, when the run started and ended, the helper process working on it and the start that process belongs to, and where in `cleanup.log` the run's lines begin. A run that was cut short, because the helper ended or the device restarted in the middle of a job, is taken up again at the next start, or when Run Onboarding is pressed again: the job that was cut short runs again, and its own records say how far it had got.

### Permanent, and required

What onboarding changes is permanent. Each job keeps copies of what it changes only until the restart that follows it. When the helper has found the device reachable after that restart, it deletes the copies: see After a restart under Cleanup, and Bundled upgrades under Patches. No button and no command puts anything back, and the question the button asks says so.

Onboarding is finished when nothing is left of the two lists, every upgrade that came with the app is installed, and all of it is permanent. The helper then adds `fleetfinch-onboarding (= 1)` to the `Provides` line of dpkg's entry for `com.fleetfinch.base`. That line is what makes onboarding a prerequisite. Every other package of the Fleet Finch ecosystem is to declare `Depends: fleetfinch-onboarding (>= 1)` in its `control` file, and dpkg, which the desktop app and any other installer go through, will not set such a package up on a device that has not finished. The desktop app's own check of a package's dependencies reads `Provides` as well, so it refuses before it copies anything. The number goes up when a later onboarding does something an app needs.

Two packages do not declare it: Fleet Finch itself, which runs onboarding, and Finch Logs, which is optional and is there to record it.

In the app, the cover stays until then. It is on while anything is left of the two lists, an upgrade that came with the app is not installed, or a change has not been through its restart. In the last case alone it shows Restart this device to finish onboarding in place of the button, since there is nothing for a run to do. Before the app has read the device for the first time it shows Checking.

The app remembers the last answer, so a device that has finished is not covered for the second or two its first reading takes at each start. The cover comes back by itself when a later build brings an upgrade that is not installed yet, which is also the only place the button is: Utilities no longer has it. The progress page and the questions the button asks are shown above the cover.

### The progress page

`app/FFOnboardingController.m` follows the desktop app's activity pane. It shows when the run started, then each step with an icon for its state (an empty circle for one not started yet, a spinner for the one running, a tick, or a red mark for the one that stopped the run), its result or what it is doing now, and a progress bar while a job reports how far it has got. Below that come the run's lines from `cleanup.log`, the newest last, the last 400 to 500 of them, with onboarding's own lines in bold.

The page covers the tab bar, so nothing else in the app can be reached from it. While the run goes on, a strip at the top and another at the bottom say Please stay on this page until onboarding is complete, the app ignores every touch, and the screen does not lock itself. When the run ends the strips go, touches work again, and Done closes the page.

The app opens the page by itself whenever it starts, or the store sees a run going on, so after each restart the device comes back to it. A run counts as going on while its record says so and the helper process it names is still alive in this start, or while the device is about to restart. If that process is gone, the page says the helper stopped, gives touches back and offers Done, and Run Onboarding takes the run up again. If the helper has not taken the request after 30 seconds, the page says it did not answer and gives touches back.

### The Home button

iOS gives an app no way to switch the Home button off. That takes a tweak inside SpringBoard, and the device has no Substrate to load one, or Guided Access, which an app can start only on a managed device. So the helper keeps Fleet Finch in front instead. Once a second while a run goes on, if the screen is unlocked and Fleet Finch is not the app in front, it opens Fleet Finch again with `SBSLaunchApplicationWithIdentifierAndLaunchOptions`, which SpringBoard allows to a program with the `com.apple.springboard.launchapplications` entitlement; the helper carries it now. A press on Home, the app switcher, a multitasking gesture or a tap on a notification therefore takes the device away from Fleet Finch for about a second, and iOS then shows a Back to link for the app that was in front in between.

Which app is in front comes from the kernel's memory priorities: the app on screen sits at 10, the foreground band, drops to 3 when another app comes in front, and to 0 once iOS suspends it. `SBSCopyFrontmostApplicationDisplayIdentifier` was tried first, and on iOS 9.3.5 it returns nothing while the screen is unlocked. The sleep button still locks the screen, and the helper leaves a locked screen alone; unlocking it shows the page again. Control Center and Notification Center can still be pulled down over the page.

### From a shell

| Command                        | What it does                                                                                 |
| ------------------------------ | -------------------------------------------------------------------------------------------- |
| `fleetfinch onboarding status` | The steps of the last run with their state and result, and what is left to do                |
| `fleetfinch onboarding run`    | Starts a run through the helper and prints its log until the run ends or the device restarts |
| `fleetfinch onboarding done`   | Whether onboarding is finished and permanent; exits with 1 if it is not                      |

### What it was tested on

The test iPad 2 on iOS 9.3.5, on 2026-11-30. Everything was already removed and installed there, so each run had a little put back first.

- Nothing left to do, from the command line: the run ended at once with every step done and no restart.
- Leftovers of Removed Apps (4 things) put back and awk undone, then Run Onboarding pressed through the test hook: the stock apps and services step removed the 4 things (23.1 MB), the device restarted and passed its check, Remove Cydia showed nothing left, awk was installed, the device restarted and passed its check again, and the run was complete after 8 minutes. After both restarts the device came back to the page with touches ignored. One of the two starts came up with the system volume read-only, and the helper made it writable again.
- awk undone once more, and a second run with the check of the app in front by memory priority. During the check after the restart, with Settings opened over the page, Fleet Finch was in front again within a second; killed, it was running in front again within a second; with the screen locked, the helper left it locked for six seconds until it was unlocked. Done closed the page, and Utilities had no button left.
- An iPhone-only build: the finished page, the page waiting for the helper with both strips, and the page after the 30 seconds were up.

Not tested: a run with the whole stock list and Cydia still installed (each job takes as long as when its own button is pressed: about 20 minutes for the stock list), a run in which a job or a check fails, a real press on the Home button, a device with a passcode, and any other model.

The run that settled it, on 2026-11-30 from 13:22 to 13:59, on the iPad 2 freshly restored and set up again: the whole of onboarding in one go, with Finch Logs recording.

- All six steps done: 4,075 stock things removed (941 MB freed), a restart, Cydia removed (41 things), a restart, all 26 upgrades installed, a restart, and each check after a restart passed. `fleetfinch cleanup check`, `cydia check` and `patches check` passed afterwards, and the helper's log has no problem line among its 4,469.
- Finch Logs holds two crash reports from the run, both of the Calendar widget at the moment its app was removed, and the same warnings every start of this device shows. iOS noted the helper twice without stopping it: once three minutes into the removal, when it had used half a processor throughout, and once near the end of the upgrades, when it had grown past its 48 MB mark. The second was memory that built up across the 26 upgrades of one run, and each upgrade now gives its memory back before the next; that change has not been through a run of its own.
- The build without put-back was installed on that device afterwards. Its helper deleted the copies of 4,075 stock things and 36 Cydia things and what the 26 upgrades had replaced, 1.0 GB on the data volume, in about ninety seconds, and wrote the sizes to `removed.plist`; the pages and `cleanup status` show the same 955 MB and 14.9 MB as before. `fleetfinch onboarding done` then answered finished, and `com.fleetfinch.base` provides `fleetfinch-onboarding (= 1)`.
- A throwaway package that depends on `fleetfinch-onboarding (>= 1)` installed, and one that depends on `(>= 2)` was left unconfigured by dpkg with the reason; both were purged.
- The pages were read through the test hook: no put-back button on the three pages, Nothing to do on each.

Not tested: the desktop app refusing such a package, the helper's own put-back after a failed check, and a device that goes through onboarding from the start with this build, where the copies are deleted during the Restart and check steps.

The cover, later on 2026-11-30, on the same iPad, which has finished onboarding:

- A build made to think onboarding unfinished and something left to do showed the cover over the whole screen, the tab bar and the navigation bar included, with the three lines and the button.
- An iPhone-only build made to think onboarding unfinished with nothing left to do showed the three lines, the first on two lines, and Restart this device to finish onboarding, with no button.
- The build as it is showed Home and the tab bar uncovered.

Not tested: a device that has not been onboarded, where the cover is real and its button starts a run; a touch on the cover; and the cover coming back after an update that brings a new upgrade.

## Cleanup

Stock Apps and Services (`app/FFCleanupController.m`) removes what `app/Resources/Cleanup.plist` lists. A removal is permanent once the device has restarted and passed its check. The list is made of groups, and a run goes through them in the order they are written: the stock apps first, then files on the system volume that nothing needs any more, then launch services. A group may carry a `models` list, and is then left out on any other model: the cellular radio software, for one, is only unused on an iPad without a cellular radio. Removing the apps first takes away most of what asks the background services for work, so the services can be judged with their clients gone.

The page shows what is removed and what is still installed with the space each takes, the free space on the system volume, each group and a red Remove Stock Apps and Services button while anything is left. A tap on a group lists what is in it (`app/FFCleanupGroupController.m`) with a button to remove that group alone. Every button asks first.

### How a removal is made

The app runs as `mobile` and cannot change the system volume. It writes a request file into `/private/var/mobile/Library/FleetFinch/Requests`, and launchd, which watches that folder, starts `fleetfinch serve` as root. The helper posts `com.fleetfinch.app.cleanup.changed` as it goes and the app follows it through `/private/var/FleetFinch/progress.plist`, which the pages and the progress strip both show.

For each thing on the list the helper:

1. Makes sure the system volume can be written. A jailbroken start now and then leaves it read-only (about one in twenty on the test device); the helper remounts it with `/sbin/mount -u -w /`, and stops with a message if that does not work.
2. Refuses it unless it is on the list, sits in one of the system volume's folders, and is not something the device needs to start, to be reached, or to keep Safari, Settings, SpringBoard and Fleet Finch (`FFKeptTrees` and `FFKeptFiles` in `tool/FFCleaner.m`).
3. Copies it to `/private/var/FleetFinch/Removed`, under the same path it had, and compares the copy with the original. The copy is there only until the batch has passed its check after a restart.
4. Writes its path to the batch's list in `/private/var/FleetFinch/Batches`, then deletes the original.

`/private/var/FleetFinch/cleanup.plist` records each run as a batch, and the batch is written there before its first change, so a run that is cut short is still known. `/private/var/FleetFinch/cleanup.log` keeps a line for everything done.

### Launch services

A launch service is the one kind of thing whose removal can make the device unreachable while it is still running, so it gets its own treatment. A definition that launchd does not load on this hardware (its `LimitLoadToHardware` or `LimitLoadFromHardware` rules the device out) is removed as a plain file, because several definitions can share one label and unloading by the unused file would stop the one that is running. The helper waits until the processors are calm, unloads the one service with `launchctl unload`, and watches the processors for nine seconds. If they stay full, it loads the service again and leaves it where it is. That is what happens when other parts of iOS depend on the service: on iOS 9.3.5, unloading `com.apple.identityservicesd` makes eight other processes, SpringBoard and the Wi-Fi service among them, ask for it about fifty times a second each, which fills both processors and leaves no time for anything launchd starts at background priority, the SSH service included.

The helper's launch service runs at the highest priority launchd gives (`Nice` -20, `ProcessType` `Interactive`) and the helper fixes its own priority above ordinary services, so it can still load a service back, or put a batch back, on a device in that state.

### After a restart

A batch that has not been through a restart is on trial. The helper runs at every start, and if such a batch exists it waits two minutes and then checks, up to seven times twenty seconds apart, that the Home screen is running and has stayed up, the device has a network address, the SSH port answers if it did before, and the processors are not still full. The Home screen counts as having stayed up once it is two and a half minutes old and iOS's watchdog has written no `stacks+backboardd` report since the start: without a service it waits for, iOS kills and restarts the Home screen every two minutes, and restarts the device after the second time. If that holds, the batch is marked as through a restart. If it does not, the helper puts the batch back, and restarts the device once if it still cannot be reached.

Once a batch is through its restart it is permanent. The helper writes the size of each removed thing to `/private/var/FleetFinch/removed.plist`, which is what the pages and `fleetfinch cleanup status` show from then on, deletes the copies, and marks the batch as permanent in `cleanup.plist`. A device that was cleaned up by an earlier build gets the same treatment the first time this build's helper starts. Nothing can be put back after that: the only way back to the stock system is to restore the device.

### What is left of putting back

No button and no command puts anything back. Until 2026-11-30 the page had Put Everything Back, a group's page had Put This Group Back and the helper had `cleanup restore`. They were taken out once the whole list had been proven on a freshly restored device, and with them went the saving of the Home screen's arrangement.

What is left is the helper's own put-back of a batch that fails its check after a restart. It copies each thing from `/private/var/FleetFinch/Removed` to where it was, compares the copy with the kept one byte for byte, and only then deletes the kept one. The last batch goes back first and each batch backwards, so a program is back before the launch definition that runs it. A definition that loads on this hardware is loaded with `launchctl load` as soon as it is back, and the Home screen's list of apps is made again once apps have returned, where iOS puts them.

While the helper works, in either direction, the SSH service can answer late or not at all for a minute or two at a time. The helper runs above everything else, and this jailbreak's SSH service is started by launchd at background priority, so it waits. It answers again by itself.

### Reachable while asleep

An iPad on battery goes to sleep a few seconds after its screen turns off, and iOS switches the Wi-Fi chip off for the sleep unless some program has asked the Wi-Fi service to keep it joined. On the stock system the push service, `apsd`, asks for that, but only while other services are registered with it. Once the list is removed nothing asks, and the device drops off the network every time it sleeps: the test iPad could not be reached for 53 minutes, until a timer of iOS's own woke it. No single service is the cause, so trying services one at a time does not find it, and putting `apsd` back alone changes nothing, because with nothing registered it stops by itself after seventeen seconds.

So Fleet Finch asks for it itself. The launch service `com.fleetfinch.app.reach` runs `fleetfinch keep-reachable` (`tool/FFStayJoined.m`) from every start. It makes the request `apsd` made, `WiFiManagerClientSetWoWState`, and stays running to hold it: the Wi-Fi service keeps one request for each program, and Wi-Fi stays joined while any of them wants it. It takes about 1.5 MB of memory and no processor time. With it a sleeping device stays joined, a packet addressed to it wakes it, it answers, and it goes back to sleep about five seconds later, as on the stock system. `fleetfinch cleanup check` says which way the setting is.

Installing Fleet Finch over itself keeps a request in place the whole time. The package's `prerm` leaves the service running during an upgrade, so it holds the request while dpkg replaces the files. At the end, `postinst` starts `fleetfinch keep-reachable --for 20`, which holds a request of its own for 20 seconds of awake time, waits until it says it does, and only then restarts the service on the new program. Removing the package stops the service as before. Before this change the package stopped the service at the start of an upgrade, and on battery the iPad could fall asleep during the unpack, leave the network and drop the SSH session that was installing it, which happened on 2026-11-30. A device whose installed package is older than the change runs that older `prerm` first, which still stops the service, so the new `preinst` loads it again at once.

Tested on the test iPad on battery, installing over SSH in an ordinary session: over the older package, the service was back 60 ms after the old script stopped it; over a package with the change, it ran through the whole unpack and was restarted at the end under the temporary request. The iPad slept during both installs, was woken by Wi-Fi each time, and the sessions finished. With the service stopped and nothing else holding a request, `fleetfinch cleanup check` reported Wi-Fi switched off for sleep, and with only the temporary request it reported it staying joined.

On battery a connection can still fail now and then, as it can on the stock system: iOS goes back to sleep five seconds after a wake whatever is in progress, so a connection that arrives in the instant the device falls asleep gets no answer until the caller gives up. The next try is answered. A device on its charger does not sleep.

### From a shell

| Command                                         | What it does                                                                                     |
| ----------------------------------------------- | ------------------------------------------------------------------------------------------------ |
| `fleetfinch cleanup status`                     | Each group with how much of it is installed, removed or not on this device, and each batch       |
| `fleetfinch cleanup list [GROUP]`               | Each thing on the list with its state and size                                                   |
| `fleetfinch cleanup check`                      | Whether the device can be reached, awake and asleep, and any launch service without its program  |
| `fleetfinch cleanup remove [GROUP \| PATH ...]` | Removes the groups or listed paths named, or everything listed; the work is handed to the helper |

### What the list holds

The list has 4,076 things in 23 groups, in the order a run takes them. A thing is listed once: either whole or in parts, never both.

| Group                                   | Kind     | Things | What it is                                                                                                                                                                                                                                                              |
| --------------------------------------- | -------- | ------ | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Stock Apps                              | Apps     | 25     | Every app iOS put on the Home screen except Safari and Settings.                                                                                                                                                                                                        |
| Hidden Apps                             | Apps     | 45     | Apps with no icon that the removed apps and services put on the screen: sign-in dialogs, share sheets, pickers and set-up screens.                                                                                                                                      |
| iOS Update Files                        | Files    | 1      | The files iOS keeps to install a software update over the air. iOS 9.3.5 is the last version for this device.                                                                                                                                                           |
| Typing Data for Other Languages         | Files    | 69     | The dictionaries and prediction data for typing in languages other than English, and the Japanese and Chinese input engine. English stays.                                                                                                                              |
| Wallpapers and Ringtones                | Files    | 3      | The stock wallpaper pictures, the moving wallpapers and the ringtones. The wallpaper in use is kept.                                                                                                                                                                    |
| Leftovers of Removed Apps               | Files    | 4      | Files that only the removed apps and features used: the Music store's pages, the voice trigger data and the Apple Watch fonts.                                                                                                                                          |
| Fonts Not in Use                        | Files    | 71     | The fonts for scripts other than Latin (Chinese, Japanese, Korean, Arabic, Hebrew, the Indian scripts and others) and the display fonts the removed apps used. Pages in those scripts show empty boxes afterwards. The system font, the usual web fonts and emoji stay. |
| Other Things Nothing Uses               | Files    | 7      | Data and frameworks that no program on the device links, opens or has read: the word-splitting data for Chinese, Japanese and Thai, raw camera support, the update progress pictures, and the OpenCL, voice trigger, slideshow and iWork preview frameworks.            |
| Map Drawing Data                        | Files    | 1,163  | The icons, road shields, styles and fonts Maps drew its maps with. The parts of the framework that location services read stay.                                                                                                                                         |
| Speaking Voices                         | Files    | 36     | The voices that read text aloud in languages other than American English.                                                                                                                                                                                               |
| Handwriting Data                        | Files    | 6      | The models for recognising handwritten Chinese and other handwriting input.                                                                                                                                                                                             |
| Photo Effects                           | Files    | 19     | The pictures the Photos app's editing effects were made from.                                                                                                                                                                                                           |
| Sounds of Removed Apps                  | Files    | 43     | The alert tones of Messages, Mail, Calendar, the phone, payments, navigation and the Apple Watch. The keyboard, lock, power, screenshot and other system sounds stay.                                                                                                   |
| Cellular Radio Software                 | Files    | 3      | The program that runs the cellular radio and its two launch definitions, which launchd does not load on a Wi-Fi iPad 2.                                                                                                                                                 |
| Translations                            | Files    | 2,198  | The wording of iOS in languages other than English, and the spelling dictionaries of those languages. Folders that take no space of their own are left.                                                                                                                 |
| Leftovers of iCloud and Online Services | Files    | 91     | Small programs, sign-in plug-ins, settings panels and lock screen plug-ins of iCloud, Apple ID, Find My iPad, Wallet, Mail, the social networks and the Apple Watch, which nothing on the device has used.                                                              |
| Software Update and Diagnostics         | Services | 20     | The services that look for updates to iOS and to its time zone data, and that gather and send usage and diagnostic reports to Apple. Crash reports are still written.                                                                                                   |
| Messages, FaceTime and Calls            | Services | 12     | The services behind iMessage, FaceTime, call history and the blocked callers list. The identity service they share stays, because Wi-Fi, location and the Home screen ask for it without pause when it is gone.                                                         |
| iCloud, Apple ID and Push               | Services | 28     | The services behind iCloud, Find My iPad, Family Sharing, Apple ID sign-in, iCloud backup and Apple's push notifications.                                                                                                                                               |
| Stores, Media Library and Sync          | Services | 38     | The services behind the App Store, iTunes Store, Music, Game Center, Home, Health, Maps, Tips, iTunes sync, the stores' copy protection, and the calendar, contacts and photo libraries of the removed apps.                                                            |
| Other Services Not in Use               | Services | 46     | Services of features nothing on this device uses: the set-up helper, device management, VPN and hotspot helpers, search, shared web passwords, asset downloads, usage prediction, storage on camera adapters and the location extras that only apps used.               |
| Cellular Helpers                        | Services | 6      | The helpers the cellular service starts for carrier settings and carrier updates, on an iPad without a cellular radio. The cellular service itself stays, because the Home screen asks for it without pause when it is gone.                                            |
| Programs of Removed Services            | Services | 142    | The programs those services ran, each used by no launch service that is left.                                                                                                                                                                                           |

### What stays

Four services were tried, looked removable at first, and are kept. Each shows a way a removal can go wrong that asking whether SSH answers a minute later does not show.

| Service                       | What happens without it                                                                                                                                                                                                          |
| ----------------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `com.apple.identityservicesd` | Eight processes that use it ask for it about fifty times a second each. Both processors fill within fifteen seconds and SSH stops answering. Loading it again cures it in twelve seconds                                         |
| `com.apple.imagent`           | No load to speak of, but the Home screen asks for it once a second for good and writes four log lines each time                                                                                                                  |
| `com.apple.accountsd`         | Nothing until the next restart. Then `identityservicesd` cannot serve the Home screen, iOS's watchdog kills the Home screen every two minutes, and the device restarts itself after the second time, while SSH goes on answering |
| `com.apple.CommCenter`        | Nothing while it is only unloaded. After the next restart the Home screen asks for it nine times a second for good, on an iPad that has no cellular radio                                                                        |

Left alone without a trial, because of what they do: profiles and certificates (`profiled`), the activation state read at every start (`mobileactivationd`), app installs (`installd`, `misagent`), the USB services of lockdown, crash reports, accessibility, the keyboard, sound and video, networking and time, the cache and storage maintenance jobs, the migration that a start can wait for (`datamigrator`), and the battery log behind the Battery pane of Settings. The Latin fonts, the fonts web pages ask for, emoji and the two other English wordings (`en_GB`, `en_AU`) stay as well.

Location Services and Bluetooth stay because they are wanted, not because the device needs them: `locationd`, and `BTServer` with its four helpers, `BlueTool` and the four accessory services of the dock connector (`iapd`, `iap2d`, `iapauthd`, `iaptransportd`). The now-playing service (`mediaremoted`) stays with them, because it hands the play and pause buttons of a headset or speaker to the app that is playing. The fourth test removed all of these without a fault. They were put back afterwards and taken off the list. Together they cost 20 MB of the system volume and about 24 MB of free memory.

### What the system log shows afterwards

A device without the list still asks for a few of the removed services. Each request below comes a set number of times and then stops, and none of them is a fault. They were counted over 46 hours on the test iPad, most of them spent asleep on battery, in which no service restarted, no crash report was written and no memory was paged out.

| When                                                        | What the system log shows                                                                                                    | Why                                                                                                |
| ----------------------------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------- | -------------------------------------------------------------------------------------------------- |
| While sound or video plays                                  | `rtcreporting`: "The connection to service named com.apple.rtcreportingd was invalidated", about a dozen lines for each play | The media service reports on playback to a service that is removed                                 |
| At the first wake after midnight, and when the screen wakes | `SpringBoard`: "Received error from calaccessd connection" and "Error getting all calendars", 10 to 14 lines                 | The Home screen asks the calendar service for the day                                              |
| Every two to three hours                                    | `com.apple.CDScheduler`: "Failed to get forecast" and "Failed to read UserNextSleepPeriod from contextstore", seven lines    | The scheduler of background jobs has no usage predictions to go by, and runs its jobs all the same |
| At each start                                               | `kbd` asks once for `com.apple.bird.token`, and `SpringBoard` once for `com.apple.calaccessd`, two lines each                | The keyboard looks for iCloud Drive, the Home screen for the calendar                              |
| When Game Center is opened in Settings                      | `Preferences`: "Could not get services from gamed", twice                                                                    | Settings keeps its Game Center, iCloud and iTunes & App Store rows                                 |

Two more look like trouble and are iOS's own, logged before anything was removed: the "Error requesting proactive time check job" of `timed` at each of its clock checks, and the "assertion failed" lines of launchd at a start. Asleep on battery, the device wakes itself for six seconds about once an hour for that clock check.

### What the list was tested on

Everything on the list was removed from an iPad 2 (`iPad2,1`) on iOS 9.3.5, four ways:

1. The launch services one at a time, with restarts in between, to find the ones that have to stay.
2. Group by group, and then what was left in one run of the button.
3. All of it put back with Put Everything Back, a restart, and then the whole list in one run of the button from that put-back system, with a restart after it.
4. After a second look at what still ran: 26 more services tried one at a time, of which one has to stay, and 91 small leftover files. Then everything put back once more, a restart, and the whole list of 4,100 in one run, with a restart after it.

The fourth test also removed Location Services, Bluetooth and the now-playing service, 24 of those 4,100 things. They were put back afterwards and taken off the list. The table shows the device after that, four minutes after a restart.

Safari, Settings, the keyboard, video with sound and SSH were checked afterwards and through restarts, and SSH was checked with the device asleep on battery. On any other model or version the page says so before it removes anything. The typing data group keeps English only, and a web page in a script whose font is removed shows boxes in place of letters.

|                           | Before            | After                                   |
| ------------------------- | ----------------- | --------------------------------------- |
| Free on the system volume | 105 MB (95% full) | 1,059 MB (48% full)                     |
| Apps in `/Applications`   | 77                | 7                                       |
| Launch definitions        | 254               | 105                                     |
| Launch services running   | 96 to 112         | 53                                      |
| Processes running         | 106 to 120        | 60 to 62                                |
| Memory in use             | 382 to 410 MB     | 275 MB                                  |
| Memory free               | 27 to 61 MB       | 191 MB                                  |
| Time for the whole list   |                   | 20.5 minutes to remove, 7.5 to put back |

What the third test showed:

- Put Everything Back put all 3,958 things of the list as it then was back with no problem reported. The 30,361 files, folders and links in them were compared with a listing of the kept copies taken beforehand: none missing, none extra, and every one with the same type, permissions, owner, group, link target and length. The 16,456 of them that were still on the system volume when it was listed in the afternoon have the same number of blocks as then, so the file system's compression came back with them. Extended attributes and file flags were not compared.
- After the restart that followed, launchd knew every launch service it knew on the stock system, `/System/Library/LaunchDaemons` held the same 254 definitions, eight of the apps that had been put back were opened and ran, and a Japanese web page drew in Japanese again.
- The one run of the button removed all 3,958 things with nothing refused and no service loaded back, and the helper's own check passed it after the restart.
- iOS wrote one `ExcResource_fleetfinch` report during the long run, a note that the helper had been busy for three minutes (`NON-FATAL CONDITION`). It is not a crash.

What the fourth test showed:

- The Home screen's arrangement comes back. With the stock arrangement set, the apps were removed and put back, by group and with the whole list: each time SpringBoard's arrangement read the same as the one saved, a dock of four and pages of nineteen and five icons, also after the restart that followed. Putting back a group without apps left an arrangement changed by hand alone.
- The cellular service passed while it was only unloaded and failed after a restart, so a removal is not judged until the log has been watched after a restart.
- A video played with its sound going to the speaker without the stores' copy protection and the now-playing service.
- Location Services and Bluetooth can be removed: without them the Location Services pane of Settings still opens, Safari cannot give a page the position, and Settings shows Bluetooth as unavailable. Put back and through a restart, both worked again: a position came accurate to 65 m, with `geod` and the map drawing data still removed, and Settings showed Bluetooth on and discoverable. No Bluetooth accessory was paired.
- Without the now-playing service a remote pause or play command, which is what a headset's button becomes, was accepted and never reached the app that was playing. With the service back each command arrived and the player followed it, also after a restart.
- After they were put back, a run of the whole list removed nothing, and naming any of them to `fleetfinch cleanup remove` was refused.
- The one run removed 4,099 things and freed 961 MB with nothing refused and no service loaded back, the helper's own check passed it after the restart, and port 22 answered all 53 probes during it. During the put-back before it port 22 missed 5 of 18.
- Of the services that stay, `identityservicesd` still tries to fetch its settings from Apple at every start and gives up after a set number of tries.
- Left alone overnight on battery with the whole list removed, the device slept for five and a quarter hours, in stretches of up to thirty minutes, and the first SSH connection after that was answered in two seconds. With Location Services and Bluetooth back it answered again after ten quiet minutes on battery.

Not tested: the page at iPhone width, any other model, and a Bluetooth accessory in use. The commands of a headset's buttons were sent by a tool on the device, not over Bluetooth.

[cleanup-log.txt](cleanup-log.txt) is the running record of those tests: every command sent to the iPad, what came back, and the verdict for each service.

## Cydia

A device gets its untether and its SSH service through Cydia: Carbon jailbreaks it and installs Cydia, and the iocaste untether and OpenSSH are then installed from Cydia's sources. After that Cydia has nothing left to do, and it is old and no longer maintained. Cydia under Utilities (`app/FFCydiaController.m`) removes it with everything that belongs to it, and Fleet Finch takes over the parts the device still needs.

The page shows whether Cydia is installed, the parts that stay, the groups that go and a red Remove Cydia button while it is installed. A tap on a part that stays lists what is in it (`app/FFKeptController.m`). Cydia is removed as a whole, so a group's page has no buttons of its own. `app/Resources/Cydia.plist` holds both lists.

### What Cydia's set-up put on the device

On the test iPad, set up with Carbon, the iocaste untether and OpenSSH, 1,121 files, folders and links had been added to the system volume since iOS was restored, and dpkg listed 118 packages: 34 real ones, 82 placeholders that Cydia writes to describe the device, and the two Finch apps. Every one of those 1,121 entries is either kept, removed, part of a Finch app, or named below as left alone.

### What stays

| Part               | Came as                                                                                                                                                                                             | Things | What it is                                                                                                                                                                                                                                                   |
| ------------------ | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ------ | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| iocaste untether   | `com.staturnz.iocaste` 1.0                                                                                                                                                                          | 16     | What starts the jailbreak again at every restart: the programs iOS is made to run, the files they read, and the tool that then loads the added launch services. Without any one of them the device starts without root access and cannot be reached over SSH |
| OpenSSH            | `openssh` 6.7p1, `openssl` 0.9.8zg                                                                                                                                                                  | 25     | The SSH service with its launch service, settings and host keys, the SSH tools, and the OpenSSL library they are built on                                                                                                                                    |
| Shell and Commands | `bash`, `readline`, `ncurses`, `coreutils-bin`, `grep`, `sed`, `findutils`, `diffutils`, `system-cmds`, `shell-cmds`, `darwintools`, `debianutils`, `profile.d`, `pam`, `pam-modules`, `uikittools` | 144    | The shell an SSH session starts, the commands Fleet Finch and its installers run in it, and the libraries they load                                                                                                                                          |
| Package Tool       | `dpkg`, `tar`, `gzip`, `bzip2`, `lzma`                                                                                                                                                              | 49     | dpkg, which installs Fleet Finch and Finch Logs, the archive tools it runs, and its record of what is installed                                                                                                                                              |

The untether's package owns two files, `/usr/bin/iocaste` and `/usr/lib/iocaste.dylib`. The rest of what a restart needs was written by `iocaste install` and belongs to no package, so the list names it file by file. Read from the installer and from the files it wrote, a start goes like this:

1. launchd starts `/usr/libexec/wifiFirmwareLoader`, which the untether turned into a link to Apple's own `/usr/libexec/dhcpd`.
2. `dhcpd` reads `/etc/dhcpd.conf`, which makes it run `/usr/sbin/racoon` 129 times, each time with one file from `/var/root/iocaste/stage1`. Many of those runs crash, which is how it works.
3. `racoon` is led to `/etc/racoon/stage2`, a link to `/var/root/iocaste/stage2.bin`, and on through `stage3.bin` to load `/usr/lib/iocaste.dylib`, for which it borrows the code signature of `/usr/lib/system/introspection/libdispatch.dylib`.
4. That library applies `/var/root/iocaste/patches.bin` to the kernel, makes the system volume writable, runs the firmware loader that was moved to `wifiFirmwareLoader_orig`, and loads everything in `/Library/LaunchDaemons` with `/bin/launchctl`. SpringBoard's definition was moved into that folder, so the Home screen starts once this is done.

Nothing in that chain runs a shell or anything of Cydia. The package's removal script runs `iocaste uninstall`, so removing the package through dpkg would have taken the jailbreak away at the next restart. That is the main reason dpkg no longer lists it.

The SSH service needs less than its package suggests: `sshd` loads only `libcrypto.0.9.8.dylib`, and each connection starts `/bin/sh`, which is `bash` with its `readline`, `history` and `ncurses` libraries. Once upgrades 5 and 8 are installed, `sshd` loads Fleet Finch's `libcrypto.4` and `libz.1` instead, and `bash` its readline 8.3 and ncursesw 6.6, all from `/usr/lib/fleetfinch`. The packages are kept whole all the same. The Shell and Commands part is what the desktop app's sessions, Fleet Finch's own install scripts and dpkg run.

### Taking the parts over

When Remove Cydia is pressed, the helper does this before it removes anything:

1. It looks for every one of the 234 kept paths. If one is missing it removes nothing and says which, because the list was then made for a different set-up.
2. It writes its own record, `/private/var/FleetFinch/lifted.plist`: the packages each part came as with their versions, and each of the 685 files, folders and links in the parts with its type, permissions, owner, size and SHA-256. The folders that change in use, such as the host keys in `/etc/ssh` and dpkg's database, are recorded by their presence only. `fleetfinch cydia check` compares the device with this record.

Then it removes Cydia, and once nothing of Cydia is left it sets dpkg's records of Cydia's packages aside: their entries in `status` and `available` and their files in `info` move to `/private/var/FleetFinch/Records`. That covers the packages that are removed, the packages whose files stay, and Cydia's placeholders. In their place it writes one entry of its own, `com.fleetfinch.base`. That entry is marked essential, owns no files and has no scripts, so dpkg refuses to remove it and would remove nothing if forced. Its `Provides` field names each kept package at the version it had, or, once an upgrade has replaced it, at the upgrade's version (see [Bundled upgrades](#bundled-upgrades)), and `firmware` at the version of iOS, so a package that depends on `bash`, `dpkg (>= 1.14.25-8)` or `firmware (>= 9.0)` still installs. Fleet Finch and Finch Logs depend on `firmware`, which was one of Cydia's placeholders. If dpkg cannot read its records afterwards, the helper puts them back at once.

From then on the helper refuses to remove anything that lies inside a kept path or contains one, whichever list asks.

### What goes

| Group                        | Things | What it is                                                                                                                                                                                                          |
| ---------------------------- | ------ | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Cydia                        | 1      | The app and its translations                                                                                                                                                                                        |
| Start-Up Service and Helpers | 2      | `com.saurik.Cydia.Startup`, which ran a script at every start to write Cydia's placeholders into dpkg's records again and to install any package left in a folder for it, and the helpers Cydia used to act as root |
| APT and GnuPG                | 17     | The library Cydia used to find and download packages, its sources and their keys, the tool that checked their signatures, and the icons of the BigBoss source. dpkg, which installs a package, stays                |
| Installer Patch              | 3      | A library for the app installer of iOS that nothing on the device loads, and `ldid`, which only it needed                                                                                                           |
| Development Files            | 7      | The header files and link libraries of the packages. They are for building software, and the device has no compiler                                                                                                 |
| Settings and Records         | 6      | What Cydia kept about its sources and packages, its settings, `/.cydia_no_stash`, and the `/User` link its script made at every start                                                                               |
| Caches and Logs              | 6      | The package lists Cydia downloaded, its page cache and its logs                                                                                                                                                     |

The first six groups are copied to `/private/var/FleetFinch/Removed` like everything the stock cleanup removes. The caches and logs are deleted without a copy, because Cydia downloads them again when it is opened; they are 68 MB of the 82 MB that goes.

Left alone, because they are not Cydia's: the certificate tool and the marker of the Carbon jailbreak (`/usr/local/bin/CertificateManager`, `/.installed_carbon`), the app installer and app list service of iOS as the jailbreak signed them (`/usr/libexec/installd`, `/usr/libexec/lsd`), and `/var/db/stash`, where the set-up moved the modules that `passwd` and `login` load.

### After a restart

The removal is one batch like any other. Until it has been through a restart, the helper checks at the next start that the Home screen stays up, the device has a network address and the SSH port answers, and puts Cydia back by itself if not. Once it is through, the copies are deleted and Cydia is gone for good. dpkg's records of its packages stay set aside in `/private/var/FleetFinch/Records`, which is where the helper reads the versions the kept parts came with.

When the helper puts Cydia back by itself after a failed check, it returns dpkg's records first and Cydia's files second. The order matters: loading Cydia's start-up service runs its script at once, and the script reads dpkg's `status`, spends ten seconds or more asking the device about itself, and writes the file back from what it read. If the files went first, it would read the short file and write it over the full one. The script writes the placeholders again as the device is at that moment, so their number can differ by one or two from before. Cydia's icon comes back where iOS puts a new app.

### From a shell

| Command                         | What it does                                                                                              |
| ------------------------------- | --------------------------------------------------------------------------------------------------------- |
| `fleetfinch cydia status`       | The parts that stay with their packages, each group that goes, the batches, and where dpkg's records are  |
| `fleetfinch cydia list [GROUP]` | Each thing that goes with Cydia, with its state and size                                                  |
| `fleetfinch cydia check`        | Whether every kept path is there, what has changed since it was recorded, and what a removal would refuse |
| `fleetfinch cydia remove`       | Takes the parts over, then removes Cydia                                                                  |

### What it was tested on

Tested on an iPad 2 (`iPad2,1`) on iOS 9.3.5 that already had the stock list removed, on battery. On any other model or version the page says so before it removes anything.

- Cydia was removed three times and put back twice, the first removal from the command line and the rest with the buttons on the page. A removal takes under a minute.
- Listings of every entry on both volumes, taken before the removal and after the last restart, differ on the system volume by the 476 entries inside listed things and by nothing else. No kept path is missing, and none of the 685 recorded files has changed. 82 MB left the device, 10 MB of it from the system volume, and 15 MB is kept as copies.
- The device was restarted four times without Cydia. Each time the untether ran, the added launch services were loaded, and SSH answered as root within a minute of the start. The helper's own check passed both removals that it had to judge. One of the four starts came up with the system volume read-only, the fault of this jailbreak described under [How a removal is made](#how-a-removal-is-made), which the stock cleanup met before Cydia was touched.
- With the records set aside, dpkg lists `com.fleetfinch.app`, `com.fleetfinch.base` and `com.fleetfinch.logs`, and its audit reports nothing. It installed Fleet Finch over itself, installed and purged a test package that depends on `firmware`, `bash`, `dpkg`, `openssh` and `coreutils-bin`, refused one that depends on `cydia`, and refused to remove the base entry.
- launchd's list of services differs by one: `com.saurik.Cydia.Startup` is gone. The `/User` link is not made again. The system log has no line about Cydia, APT or the patch after a restart.
- After a put-back, all 486 entries that had a copy were back with the same type, permissions, owner, size and link target, the 152 files of dpkg's `info` folder were back, and every real package's entry in `status` was identical to the one before.
- Asleep on battery, the device still woke for an SSH connection and answered it.

Two faults showed up in these tests and are fixed. The helper compared a copied link's permissions with the original's and refused `/usr/include`, because two links in it have permissions no link of Apple's has; a copy of a link now gets the original's permissions and times. And the first put-back returned the files before the records, which lost 34 entries from dpkg's `status` the way the section above describes; they were written back from a copy taken beforehand.

Not tested: Cydia itself after a put-back, which was not opened; the helper putting Cydia back by itself after a failed restart, which no restart called for; a device set up with another jailbreak or untether, where the first step of the helper should refuse; the page at iPhone width.

## Patches

Apply patches under Utilities (`app/FFPatchesController.m`) opens a chart of the packages that the four kept parts depend on: the iocaste untether, OpenSSH, the shell with its commands, and the package tool. It is the stock of what a patch will have to upgrade. A second chart under it, Rest of the System, lists the same four things for what else the system volume holds. The page shows only the rows that an upgrade bundled with the app replaces, because nothing can be done there about the others: 21 of the 24 packages, and the root certificates and the time zone data of the rest of the system. The untether, `darwintools`, `profile.d`, iOS and the libraries inside it, Safari, WebKit, `launchctl` and the three Finch packages are left off the page; the tables below still give their versions. Utilities' Patches line says how many of the bundled upgrades are installed, such as 26 of 26 installed. The button at the top right, Install all upgrades, installs the upgrades that came with the app, one at a time, and a section above the charts lists them with their state: see Bundled upgrades below.

| Column                          | Where it comes from                                                                                                |
| ------------------------------- | ------------------------------------------------------------------------------------------------------------------ |
| Package name                    | The 24 packages the kept parts came as, from `app/Resources/Dependencies.plist`, in the order of the parts         |
| Package version                 | Read on the device: dpkg's records first, then the record Fleet Finch wrote when it took the parts over from Cydia |
| Satisfies dependency for app(s) | The kept parts that need the package, worked out from the `needs` lists in `Dependencies.plist`                    |
| Current version                 | The newest release of the same software, from `Dependencies.plist`, as it was on the date in its `checked` field   |

A current version is drawn in the tint color where it is newer than the package version. `FFVersionIsNewer` in `app/FFDependencies.m` orders versions the way dpkg does. A name in brackets under a current version is the name the software goes by now. The store reads the list and the versions in the background with everything else, so the page only draws, and it shows one line, Packages, Checking, until the first reading is there.

### What the stocktake found

Taken on the test iPad on 2026-11-29 from three things: the files of the 24 packages, read from copies whose SHA-256 is the one Fleet Finch recorded when it took the parts over, dpkg's set-aside records, and Finch Logs' record of the libraries that running programs have loaded. The helper's own check found none of the 555 recorded files changed that day.

| Package                | On the test iPad | Needed by                    | Newest release         | Looked up at                                     |
| ---------------------- | ---------------- | ---------------------------- | ---------------------- | ------------------------------------------------ |
| `com.staturnz.iocaste` | 1.0              | untether                     | 1.0                    | `lukezgd.github.io/repo`, `github.com/staturnzz` |
| `openssh`              | 6.7p1-13         | OpenSSH                      | 10.6p2                 | `cdn.openbsd.org/pub/OpenBSD/OpenSSH/portable`   |
| `openssl`              | 0.9.8zg-13       | OpenSSH                      | 4.1.0                  | `github.com/openssl/openssl`                     |
| `bash`                 | 4.0.44-16        | OpenSSH, shell, package tool | 5.3.20                 | `ftp.gnu.org/gnu/bash`, 5.3 with its 20 patches  |
| `readline`             | 6.0-8            | OpenSSH, shell, package tool | 8.3                    | `ftp.gnu.org/gnu/readline`                       |
| `ncurses`              | 5.7-15           | OpenSSH, shell, package tool | 6.6                    | `ftp.gnu.org/gnu/ncurses`                        |
| `coreutils-bin`        | 8.12-9           | shell, package tool          | 9.12                   | `ftp.gnu.org/gnu/coreutils`                      |
| `grep`                 | 2.5.4-3          | OpenSSH, shell, package tool | 3.12                   | `ftp.gnu.org/gnu/grep`                           |
| `sed`                  | 4.1.5-8          | OpenSSH, shell, package tool | 4.10                   | `ftp.gnu.org/gnu/sed`                            |
| `findutils`            | 4.2.33-7         | shell, package tool          | 4.11.0                 | `ftp.gnu.org/gnu/findutils`                      |
| `diffutils`            | 2.8.1-6          | shell, package tool          | 3.12                   | `ftp.gnu.org/gnu/diffutils`                      |
| `system-cmds`          | 433.8-14         | OpenSSH, shell               | 1042.120.1             | `github.com/apple-oss-distributions/system_cmds` |
| `shell-cmds`           | 118-7            | shell                        | 329                    | `github.com/apple-oss-distributions/shell_cmds`  |
| `darwintools`          | 1-5              | shell                        | 1-5                    | `apt.saurik.com`, which is its only source       |
| `debianutils`          | 3.3.3ubuntu1-1p  | shell                        | 5.24                   | `deb.debian.org/debian/pool/main/d/debianutils`  |
| `profile.d`            | 0-2              | shell                        | 0-2                    | `apt.saurik.com`, which is its only source       |
| `pam`                  | 32.1-4           | OpenSSH, shell               | 35 as OpenPAM          | `github.com/apple-oss-distributions/OpenPAM`     |
| `pam-modules`          | 36.1-5           | OpenSSH, shell               | 217.100.6              | `github.com/apple-oss-distributions/pam_modules` |
| `uikittools`           | 1.1.12           | shell                        | 2.1.8 as uikittools-ng | `github.com/ProcursusTeam/uikittools-ng`         |
| `dpkg`                 | 1.18.10-12       | package tool                 | 1.23.12                | `deb.debian.org/debian/pool/main/d/dpkg`         |
| `tar`                  | 1.29-10          | package tool                 | 1.35                   | `ftp.gnu.org/gnu/tar`                            |
| `gzip`                 | 1.6-7            | package tool                 | 1.15                   | `ftp.gnu.org/gnu/gzip`                           |
| `bzip2`                | 1.0.5-8          | package tool                 | 1.0.8                  | `sourceware.org/pub/bzip2`                       |
| `lzma`                 | 4.32.7-5         | package tool                 | 5.8.4 as XZ Utils      | `github.com/tukaani-project/xz`                  |

Twenty-one of the 24 have a newer release. The three that do not are the untether and two small packages that exist only for jailbroken devices. Three of the 21 go on under another name: Apple replaced its `pam` with OpenPAM, LZMA Utils ended with 4.32.7 and XZ Utils took its place, and uikittools-ng is another team's successor to `uikittools`.

The source these packages came from has nothing newer. The package list of `apt.saurik.com`, read the same day, names every one of its 23 packages at exactly the version that is installed, and the source of the untether lists 1.0. So no upgrade can be downloaded as a package for this device: each one has to be built for it.

### How a part comes to need a package

In `Dependencies.plist` each package has a `needs` list, the other kept packages it needs directly:

- the ones its dpkg record declares in `Depends` or `Pre-Depends`. `Pre-Depends: dpkg (>= 1.14.25-8)` is left out, since it names the installer a package wants, not something it runs with;
- the ones whose library one of its programs links, read from every program file with `otool -L`;
- the ones a program of it starts, read from the program's text and from the first line of every script, and kept only where the name is a command it runs. `sshd` starts `/bin/sh` for every session and names `/usr/bin/passwd`, `dpkg` runs `sh`, `rm`, `tar` and `diff`, `tar` runs the compressors and `/bin/sh`, and the helper scripts of `gzip`, `lzma` and `openssl` are shell scripts.

A part needs a package when it is made of it or reaches it through these lists, however many steps away. That is why OpenSSH is named beside `grep`: `sshd` starts `bash`, and the `bash` package declares `grep`.

Not everything a part needs is a package, and the chart leaves those things out because no package upgrade reaches them:

- The untether needs no other package. Besides its own two files it runs on Apple's `racoon`, `dhcpd`, firmware loader and `libdispatch`, and on `/bin/launchctl`, which the Carbon bootstrap installed and no package owns.
- Every program links `libSystem`, and `libgcc_s`, `libiconv`, `libz`, `libbz2` and `libstdc++` are iOS's own as well.
- `bash` asks for `/usr/lib/libncurses.5.dylib`, and iOS answers with its own ncurses from the shared library cache, a library called `libncurses.5.4.dylib` that reports version 5.7. The file of that name from the `ncurses` package is never loaded. `libreadline` and `libhistory` do load from the package's files. Once upgrades 7 and 8 are installed, `bash` loads readline 8.3 and ncursesw 6.6 from `/usr/lib/fleetfinch` instead.

Two more things a rebuild has to know: the programs of these packages are built for ARM without naming a processor model, as packages for the first iPhones were, with `uikittools` built for ARMv6 and the untether for ARMv7. And `c_rehash` and `CA.pl` from `openssl` are Perl scripts on a device that has no Perl.

### The rest of the system

Apple's own parts of iOS have no releases of their own. They change only with iOS, so in the second chart the iOS row stands for all of them: about 1,900 apps, services, frameworks and libraries by Finch Logs' count. What gets a row of its own is whatever else on the system volume is released under its own version:

- Safari and its web engine, WebKit;
- the two sets of data that go out of date by themselves, the trusted root certificates and the time zone rules;
- the libraries and programs from projects outside Apple that are built into iOS and say which release of their project they are;
- `/bin/launchctl`, which the Carbon bootstrap added and no package owns;
- Fleet Finch's own three packages.

| Name                  | On the test iPad | Read          | Needed by                                             | Newest release | Looked up at                                        |
| --------------------- | ---------------- | ------------- | ----------------------------------------------------- | -------------- | --------------------------------------------------- |
| iOS                   | 9.3.5            | on the device | everything                                            | 9.3.5          | `api.ipsw.me`, the newest Apple signs for `iPad2,1` |
| Safari                | 9.0              | on the device | Safari                                                | 27.2           | Apple's Safari release notes                        |
| WebKit                | 601.1.46         | recorded      | shell, Fleet Finch, Finch Logs, Safari, Settings, iOS | 625.2.8        | the same notes, which give Safari 27.2 as 20625.2.8 |
| Root certificates     | 2015111600       | on the device | everything but the package tool                       | 2026040100     | Apple's published certificate source, see Upgrade 1 |
| Time zone data        | 2016e            | on the device | everything                                            | 2026f          | `data.iana.org/time-zones/tzdb/version`             |
| zlib                  | 1.2.5            | recorded      | everything                                            | 1.4            | `github.com/madler/zlib`                            |
| bzip2                 | 1.0.6            | recorded      | everything                                            | 1.0.8          | `sourceware.org/pub/bzip2`                          |
| XZ Utils              | 5.0.5            | recorded      | everything but the package tool                       | 5.8.4          | `github.com/tukaani-project/xz`                     |
| libarchive            | 2.8.3            | recorded      | everything but the package tool                       | 3.8.11         | `github.com/libarchive/libarchive`                  |
| libiconv              | 1.11             | recorded      | everything                                            | 1.19.1         | `ftp.gnu.org/gnu/libiconv`                          |
| ncurses               | 5.7              | recorded      | OpenSSH, shell, package tool, iOS                     | 6.6            | `ftp.gnu.org/gnu/ncurses`                           |
| SQLite                | 3.8.10.2         | recorded      | everything but the package tool                       | 3.54.1         | `sqlite.org`                                        |
| libxml2               | 2.9.2            | recorded      | everything but the package tool                       | 2.15.4         | `download.gnome.org/sources/libxml2`                |
| libxslt               | 1.1.28           | recorded      | shell, Fleet Finch, Finch Logs, Safari, Settings, iOS | 1.1.45         | `download.gnome.org/sources/libxslt`                |
| ICU                   | 55.1             | recorded      | everything but the package tool                       | 79.1           | `github.com/unicode-org/icu`                        |
| libpcap               | 1.5.3            | recorded      | iOS                                                   | 1.11.1         | `tcpdump.org/release`                               |
| ppp                   | 2.4.2            | recorded      | iOS                                                   | 2.5.5          | `github.com/ppp-project/ppp`                        |
| launchctl             | 756.1.1          | recorded      | untether, package tool, Fleet Finch, Finch Logs       | 756.1.1        | nothing newer exists for it                         |
| `com.fleetfinch.app`  | 0.1.0            | on the device | Fleet Finch                                           | 0.1.0          | this repository                                     |
| `com.fleetfinch.logs` | 1.0.0            | on the device | Finch Logs                                            | 1.0.0          | this repository                                     |
| `com.fleetfinch.base` | 0.1.0            | on the device | Fleet Finch, Finch Logs                               | 0.1.0          | this repository                                     |

Sixteen of the 21 have a newer release. The five that do not are iOS, `launchctl` and Fleet Finch's own three packages.

The versions inside iOS were not taken from file names, which mislead: `libncurses.5.4.dylib` reports ncurses 5.7, and `libbz2.1.0.5.dylib` reports 1.0.6. A throwaway program on the iPad asked each library through its own function or variable, such as `zlibVersion`, `sqlite3_libversion` and `curses_version`, and `pppd` was asked for its version. These libraries live in the shared library cache and cannot change without a new one, so the list records their versions for build 13G36 and the app shows them on that build only. On any other build they read Not checked. The versions of iOS, Safari, the certificates and the time zone data are read from the device every time, so a patch that replaces the certificates will show here.

Needed by comes from the device's own record of what links what. Finch Logs has read the libraries that each of the 1,708 programs, libraries and plug-ins on the device links, the 915 in the shared library cache among them. An app needs a library when one of its programs reaches it through those links, however many steps away. The apps are the four parts of the first chart, each with the packages it reaches there, then Fleet Finch, Finch Logs, Safari with the helper processes of WebKit, Settings, and iOS, which stands for every other program on the device. Everything means all nine. Four rows are not libraries and were set by hand: iOS and the time zone data are needed by all, the certificates by whatever reaches `Security.framework`, and `launchctl` by the untether, which loads the added launch services with it, by dpkg, which looks for it before an install, and by the install scripts of both Finch packages.

Most libraries are needed by nearly everything, because the frameworks every app starts with link them: Foundation alone links `libarchive`, `libxml2` and ICU. The rows that stand apart are the useful ones. Only iOS's own services use `libpcap` and `pppd`, and the package tool reaches very little of iOS.

Left out, because nothing on the device says which release of their project they are:

- libraries that carry only Apple's own build numbers: libedit 43, the BIND resolver 60, OpenBSM 28.1, CMPH 6, CRFsuite 37, marisa-trie 3, Protocol Buffers, Heimdal 453.40.10, the IPsec tools with `racoon` 292.40.4, libc++ 237.2 and libstdc++ 104.2;
- HTML Tidy, whose release here is named by its date, 31 October 2006, where today's is 5.8.0;
- copies of other projects' code inside Apple's frameworks, such as the libpng and libtiff in ImageIO and the zlib in `libcompression`.

Three more things the look-ups showed. 9.3.5 is still the newest iOS that Apple signs for this model, so the iOS row cannot move. Apple's own page gives 2015111600 as the certificate list of iOS 9, the one on the device, and 2025082000 as the newest it lists. The source Apple publishes for its newest systems carries a later one, 2026040100, which is what the chart shows as current and what the first upgrade installs. And ICU 55.1 carries Unicode 7.0 and its own copy of the time zone rules, 2016e as well.

### Keeping the list current

`Dependencies.plist` has the date of the look-up in `checked` and one entry for each package: `id`, `current`, `needs`, and `successor` where the software goes by another name now. The order of the entries is the order of the rows. To bring it up to date, look up each package at the place the table above names, change `current` and set `checked` to the day. The parts and which packages they are made of come from `Cydia.plist`, so they are not repeated here.

The second chart is the `system` entry of the same file: the `model` and `build` its recorded versions were read on, `apps`, the nine names that Everything stands for, and `items`. An item has `id`, `current` and `users`, and says where its version comes from: `plist` and `key` for a value in a property list on the device, `file` for the first line of a file, `recorded` for a version that holds for that build of iOS, or none of these for a package that dpkg lists. `upgrade` names the bundled upgrade that replaces an item, which is what puts the item on the page; the root certificates and the time zone data have one. A row of the first chart is on the page when an upgrade's `upgrades` list names its package. The current versions of the three Finch packages are written there by hand and have to follow their `control` files.

### Bundled upgrades

The upgrades come with the app. They are in `app/Resources/Patches`, which the package installs as `/Applications/FleetFinch.app/Patches`:

| Path                  | What it is                                                                                                     |
| --------------------- | -------------------------------------------------------------------------------------------------------------- |
| `Patches.plist`       | The folders of the upgrades, in the order they are installed                                                   |
| `NN-name/patch.plist` | One upgrade: what it is, what it needs, its files and links, what it takes away, and the checks it has to pass |
| `NN-name/files/`      | The new files, laid out by the path each one is installed at                                                   |
| `NN-name/checks/`     | Scripts that the upgrade's checks run, where it has any                                                        |

`Patches.plist` lists 26 upgrades. [The upgrades](#the-upgrades), below, gives their order and what each one does.

What `patch.plist` holds:

| Key                                         | What it holds                                                                                                                                                                                                              |
| ------------------------------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `id`, `title`, `version`, `about`, `source` | What the upgrade is, in words, and what it was made from                                                                                                                                                                   |
| `needs`                                     | The upgrades that have to be installed first, because this one links their libraries or cannot work without them                                                                                                           |
| `upgrades`                                  | The rows of the first chart that show this upgrade's version once it is installed                                                                                                                                          |
| `files`                                     | For each file its `path` on the device, `mode`, `size` and `sha256`, `owner` and `group` where not root and wheel, and `expects` where the file it replaces has to be the stock one: the SHA-256 values that file may have |
| `links`                                     | Symbolic links to make, each a `path` and a `target`                                                                                                                                                                       |
| `removes`                                   | Paths to take away                                                                                                                                                                                                         |
| `restarts`                                  | Programs to end once everything is in place, so that they start again and read their new files                                                                                                                             |
| `checks`                                    | What has to hold once the upgrade is in place                                                                                                                                                                              |

There are four kinds of check:

| Kind          | It passes when                                                                                                                                                    |
| ------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `trust-store` | iOS says it has loaded that version of its trusted certificates                                                                                                   |
| `runs`        | A program run with the arguments given ends within 30 seconds with the status given, 0 unless another is named, and what it prints holds the text given           |
| `loads`       | A library loads in a process of its own within 20 seconds and has the symbol named, and what the symbol gives, called or read as a variable, holds the text given |
| `script`      | A script from the upgrade's `checks` folder, run with `/bin/sh`, ends within 60 seconds with status 0 and prints the text given                                   |

A check runs as a process of its own, in a process group of its own that is ended if it runs out of time, at normal priority, niceness 0 rather than the helper's -20, with no input and only `PATH=/usr/bin:/bin:/usr/sbin:/sbin`, `HOME=/var/root`, `TMPDIR=/tmp` and `TERM=dumb` in its environment. A library is loaded by `fleetfinch patches loads LIBRARY SYMBOL call|variable|exists`, so that a library that crashes takes only that process with it.

Install all upgrades asks first and then writes a request for the helper, as the cleanup does. `shared/FFPatches.m` reads the folder for the app and the helper, and `tool/FFPatcher.m` does the work. The helper takes the upgrades that are not installed yet strictly one at a time, in the order of `Patches.plist`, and stops at the first that fails. For one upgrade it:

1. Checks that the upgrades it needs are installed, that every file that came with the app has the checksum the upgrade lists, that the system volume can be written and that it has room, and that each file the upgrade lists with `expects` is still one of the files named there, or already the new one. If such a file has been changed on the device, it refuses the whole upgrade and changes nothing.
2. Writes the upgrade into `/private/var/FleetFinch/patches.plist` before its first change, with what the device could be reached by at that moment.
3. Takes the files in the order they are listed, then the links, then what it takes away. For each path it first copies what is there, a file or a link but never a folder, to `/private/var/FleetFinch/Patched/<id>/<version>` under the path it had, and compares the copy. A new file is written beside the old one with its owner and mode, checked against its checksum and renamed into place, so that a program which has the old file open keeps it. A link is made beside and renamed into place the same way. Folders that are missing are made, and noted, so that putting the upgrade back removes them again.
4. Ends the programs named in `restarts` and runs the `checks`.
5. Marks the upgrade as installed, and writes the `Provides` line of dpkg's entry for `com.fleetfinch.base` again from the `upgrades` rows of the installed upgrades, so that a kept package an upgrade has replaced is provided at the upgrade's version, such as `dpkg (= 1.23.12)`. If `dpkg-query` cannot read the records afterwards, the old line is put back. If any step failed, it puts back everything the upgrade had changed and says why.

An installed upgrade is on trial until the device has been restarted. At the next start the helper checks what it checks after a removal (After a restart, above), and then runs the checks of every upgrade that is on trial again. If the device cannot be reached or a check fails, it puts back every upgrade on trial by itself, the last one first. An upgrade that a restart cut short is put back when the helper next starts. If everything holds, the upgrades are permanent: the helper deletes what they replaced from `Patched` and marks them in `patches.plist`.

No command puts an installed upgrade back; `fleetfinch patches undo` was taken out on 2026-11-30. The helper puts back by itself only an upgrade that fails while it is being installed, one that a restart cut short, and the upgrades on trial when a check after a restart fails. That goes the other way: the last change first, each path from its kept copy, or taken away if the upgrade made it.

`fleetfinch cydia check` passes over the kept files of the old packages that an installed upgrade has replaced, since the upgrade's own records and checks now stand for them.

The page lists the upgrades above the charts as Not installed, as Installed, on trial until a restart, or as Installed. It has no button that puts an upgrade back; the helper's command does that.

| Command                                 | What it does                                                                                        |
| --------------------------------------- | --------------------------------------------------------------------------------------------------- |
| `fleetfinch patches status`             | The upgrades that came with the app, in order, and which of them are installed                      |
| `fleetfinch patches check`              | Whether what the installed upgrades put down is still in place, and whether their checks still pass |
| `fleetfinch patches install [NAME ...]` | Installs those not installed yet, or the ones named; the work is handed to the helper               |

### Recipes

What makes an upgrade's files is in `recipes`, one folder for each upgrade under the name it has in `app/Resources/Patches`:

| Path                        | What it is                                                                                                                                                                                                         |
| --------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| `recipes/build.py`          | Runs the recipes and compares what they make with what is checked in                                                                                                                                               |
| `recipes/tools.py`          | What every recipe uses: fetching a source and checking it, building for the device, keeping the builds other recipes link against, choosing, stripping, signing and inspecting the files, and writing the manifest |
| `recipes/NN-name/recipe.py` | One upgrade: where its source comes from, the checksum that source must have, how it is built and which of the results go onto the device                                                                          |
| `recipes/NN-name/patches/`  | Changes to the upstream source, as unified diffs, where a recipe needs them                                                                                                                                        |

| Command                                         | What it does                                                                                            |
| ----------------------------------------------- | ------------------------------------------------------------------------------------------------------- |
| `npm run build:patches`                         | Makes every upgrade's files and `patch.plist` again and replaces what differs                           |
| `npm run build:patches -- --check`              | Writes nothing: names the files that differ, and fails if there are any                                 |
| `npm run build:patches -- --fresh`              | Builds everything again from its source instead of from the builds kept in `~/.fleetfinch/build/stages` |
| `npm run build:patches -- 01-root-certificates` | The same for the recipes named, with or without `--check` and `--fresh`                                 |

A recipe is Python 3 and uses nothing beyond its standard library. The build machine also needs `make`, `patch` and a C compiler of its own, since `zic`, awk's `maketab` and byacc are built and run there, Perl for OpenSSL's `Configure`, `awk` for the tables of system-cmds' `getconf`, and `autoconf` and `automake` for debianutils, whose archive has no `configure` script. A recipe downloads its source once, into `~/.fleetfinch/sources`, and refuses a file whose SHA-256 is not the one written in the recipe. A recipe of data takes only the folders it names out of an archive and runs nothing from it. A recipe that compiles runs the upstream project's own build, in a folder of its own under `~/.fleetfinch/build` that is removed when the build succeeds and kept when it fails.

Compiling for the device uses the toolchain and SDK the app is built with, from `~/.fleetfinch/theos`: clang 11.1, `ld64` and `ldid`, with the iPhoneOS 9.3 SDK, for armv7 and iOS 9.0 and later. `tools.Build` puts a compiler `ios-cc` in front of the build, which adds the target, the SDK and the rest, and gives the build a clean environment with the usual `arm-apple-darwin-` tools. Anything newer than iOS 9 is simply not in that SDK, so a configure script finds it missing. A recipe that other recipes link against has a `stage` step, which installs its build into a folder; `tools.staged` keeps that folder in `~/.fleetfinch/build/stages` under a checksum of the recipe, `tools.py` and what the recipe itself needs, so that every recipe naming it in `NEEDS` compiles against the same build.

What the compiled upgrades put on the device follows a few rules:

- A new library is Fleet Finch's own and goes in `/usr/lib/fleetfinch`, as one file at its install name. iOS loads its own zlib, bzip2, XZ, ncurses and a dozen other libraries from the shared library cache whatever is on disk, so a newer copy needs a name iOS does not have. The old packages' libraries stay where they are, for the programs that link them until their own upgrade. PAM modules are the exception to the folder: OpenPAM looks for them in `/usr/lib/pam`, so upgrades 20 and 21 put them there as `pam_x.so.2`, beside the old `pam_x.so`.
- Programs go where the old package had them, so that scripts and people find them where they always were. New ones come beside them only where an upgrade brings them: the names of XZ Utils beside those of LZMA Utils, the helpers the new OpenSSH and dpkg need, and the tools the device never had, the 73 programs of coreutils that coreutils-bin did not have, less and awk.
- Headers, static libraries, manual pages and translations are not shipped. The device has no compiler and no `man`.
- A check script is plain POSIX `sh` and passes shellcheck, which the commit hook runs on every `*.sh` file.
- Every Mach-O file is stripped and signed with `ldid`, with entitlements where a program needs them. `tools.inspect` fails a recipe whose files hold a path of the build machine, are not plain armv7, ask for an iOS newer than 9.0, link a library that neither iOS nor the upgrades named in `needs` have, or are scripts for an interpreter the device lacks.

A recipe has to make the same bytes every time, so that `--check` can tell a changed source from an unchanged one. The checksums in `patch.plist` come from those bytes, and so does what `fleetfinch patches check` expects to find on a device that has the upgrade. A compiled recipe gets there with a fixed `SOURCE_DATE_EPOCH`, fixed `__DATE__` and `__TIME__`, its build folder recorded as `/fleetfinch/NN-name` in the file names the compiler keeps, archives without dates, and signing under each file's final name, since `ldid` names the code after the file. `ld64` makes each file's UUID from its contents.

`Patches.plist` is written by hand, because the order is a decision. `build.py` fails if it does not list exactly the folders that have a recipe.

### The upgrades

`Patches.plist` lists 26 upgrades. Together they take each of the 21 rows of the first chart that has a newer release to that release, and the root certificates and the time zone data of the second chart to theirs; the untether, `darwintools` and `profile.d`, which have no newer release, stay as they are. Two upgrades are data and 24 are compiled for the device. They put 849 files and 22 links on the device, 33,694,866 bytes, and carry 90 checks between them.

The helper installs them in the order below, one at a time, and stops at the first that fails. Only what an upgrade links, or cannot work without, forces that order, and its `needs` names it: the helper will not install an upgrade before those, nor put those back while it is installed. Two needs are not links: OpenSSL needs the certificate bundle of upgrade 1, which it reads, and system-cmds needs the modules of upgrade 21, which its `login` loads through OpenPAM. What a program only runs, such as the shell, a compressor or another package's script, is met by whichever version is installed at that moment, so it does not force an order.

Three upgrades replace something the device needs in order to be reached and repaired: OpenSSH, whose `sshd` answers port 22; bash, which as `/bin/sh` runs `sshd-keygen-wrapper` for every SSH connection and the shell of every session, dpkg's scripts, the desktop app's commands and the helper's script checks; and dpkg, which installs Fleet Finch itself. For each of the three:

- it comes after the libraries it links, and its own files go in an order that keeps it working at every moment: libraries first, and for OpenSSH `sshd-session` and `sshd-auth` before `sshd`, with `sshd_config` last;
- its checks go through the path that would lock the device out: a login through `sshd -i` with the device's own RSA host key, the pattern of the SSH wrapper run by `/bin/sh`, and a test package installed, upgraded, removed and purged by the new dpkg;
- putting it back needs none of the three: launchd starts the helper, and the helper copies the kept files back itself;
- after the restart that ends its trial, the helper checks that the SSH port answers and runs its checks again, and puts back every upgrade on trial if either fails.

| Step | Folder                 | Upgrade                                 | From                     | To         | Needs                          |
| ---- | ---------------------- | --------------------------------------- | ------------------------ | ---------- | ------------------------------ |
| 1    | `01-root-certificates` | Root certificates                       | 2015111600               | 2026040100 | nothing                        |
| 2    | `02-time-zone-data`    | Time zone data                          | 2016e                    | 2026f      | nothing                        |
| 3    | `03-zlib`              | zlib                                    | iOS's 1.2.5, which stays | 1.4        | nothing                        |
| 4    | `04-openssl`           | OpenSSL                                 | 0.9.8zg-13               | 4.1.0      | root certificates              |
| 5    | `05-openssh`           | OpenSSH                                 | 6.7p1-13                 | 10.6p2     | zlib, OpenSSL                  |
| 6    | `06-ncurses`           | ncurses                                 | 5.7-15                   | 6.6        | nothing                        |
| 7    | `07-readline`          | readline                                | 6.0-8                    | 8.3        | ncurses                        |
| 8    | `08-bash`              | bash                                    | 4.0.44-16                | 5.3.20     | ncurses, readline              |
| 9    | `09-bzip2`             | bzip2                                   | 1.0.5-8                  | 1.0.8      | nothing                        |
| 10   | `10-xz`                | XZ Utils, in place of LZMA Utils        | 4.32.7-5                 | 5.8.4      | nothing                        |
| 11   | `11-gzip`              | gzip                                    | 1.6-7                    | 1.15       | nothing                        |
| 12   | `12-tar`               | tar                                     | 1.29-10                  | 1.35       | nothing                        |
| 13   | `13-coreutils`         | coreutils, in place of coreutils-bin    | 8.12-9                   | 9.12       | nothing                        |
| 14   | `14-sed`               | sed                                     | 4.1.5-8                  | 4.10       | nothing                        |
| 15   | `15-grep`              | grep                                    | 2.5.4-3                  | 3.12       | nothing                        |
| 16   | `16-findutils`         | findutils                               | 4.2.33-7                 | 4.11.0     | nothing                        |
| 17   | `17-diffutils`         | diffutils                               | 2.8.1-6                  | 3.12       | nothing                        |
| 18   | `18-debianutils`       | debianutils, `run-parts` only           | 3.3.3ubuntu1-1p          | 5.24       | nothing                        |
| 19   | `19-dpkg`              | dpkg, with libmd                        | 1.18.10-12               | 1.23.12    | zlib, bzip2, XZ Utils, ncurses |
| 20   | `20-openpam`           | OpenPAM, in place of `pam`              | 32.1-4                   | 35         | nothing                        |
| 21   | `21-pam-modules`       | pam-modules                             | 36.1-5                   | 217.100.6  | OpenPAM                        |
| 22   | `22-system-cmds`       | system-cmds                             | 433.8-14                 | 1042.120.1 | OpenPAM, pam-modules           |
| 23   | `23-shell-cmds`        | shell-cmds                              | 118-7                    | 329        | nothing                        |
| 24   | `24-uikittools-ng`     | uikittools-ng, in place of `uikittools` | 1.1.12                   | 2.1.8      | nothing                        |
| 25   | `25-less`              | less                                    | none                     | 710        | ncurses                        |
| 26   | `26-awk`               | awk                                     | none                     | 20261106   | nothing                        |

From is what the charts show for the test iPad before the upgrade: the package version in the first chart, the version in the second, and none where the device had nothing.

Where the files go:

- Libraries go in `/usr/lib/fleetfinch`, twelve in all: `libz.1`, `libcrypto.4`, `libssl.4`, `libncursesw.6`, `libformw.6`, `libmenuw.6`, `libpanelw.6`, `libreadline.8`, `libhistory.8`, `libbz2.1.0`, `liblzma.5` and `libpam.2`. Only the upgraded programs load them. Where iOS has a library of the same project, as for zlib, bzip2, liblzma and ncurses, Apple's programs go on loading iOS's own from the shared library cache.
- PAM modules go where OpenPAM looks for them, in `/usr/lib/pam` as `pam_x.so.2`, beside the old `pam_x.so`. That folder is a link into `/var/stash`, so they land on the data volume.
- Programs go where the old package had them. New ones come beside them only where an upgrade brings them: XZ Utils' `xz`, `xzdec`, `xzdiff`, `xzgrep` and `xzmore`, with the links `unxz`, `xzcat`, `xzcmp`, `xzegrep` and `xzfgrep`, beside the LZMA names; OpenSSH's `sshd-session` and `sshd-auth` and dpkg's `dpkg-realpath` and `dpkg-error.sh`, which the new programs need; and tools the device never had: the 73 programs of coreutils that coreutils-bin did not have, less with `more`, `lessecho` and `less-osc8-open`, and awk.
- Three settings files are replaced only if they are still as they came: `/private/etc/ssl/openssl.cnf`, `/private/etc/ssh/sshd_config` and `/private/etc/pam.d/login`. The manifest gives each the SHA-256 of the stock file in `expects`, and the helper refuses the whole upgrade, changing nothing, when the file on the device is another.
- The old packages' libraries stay where they are.

Eleven rows of the second chart cannot be upgraded by putting a file in place: zlib, bzip2, XZ Utils, libarchive, libiconv, ncurses, SQLite, libxml2, libxslt, ICU and libpcap are inside the shared library cache, which iOS loads before any file of the same name. Upgrades 3, 6, 9 and 10 build Fleet Finch's own zlib, ncurses, bzip2 and liblzma for the programs that are upgraded, and those four rows go on showing the versions iOS uses. Safari and WebKit have no upgrade to make, and `ppp` is Apple's own version of it, which only iOS uses.

### Upgrade 1: root certificates

`01-root-certificates` takes the Root certificates row from 2015111600 to 2026040100. It is data only; nothing in it is compiled.

iOS 9 keeps the certificates it trusts in `/System/Library/Security/Certificates.bundle`, and `securityd` reads them once, when it starts. It checks a signature only on a replacement that was downloaded, which this device never had, and none on the bundle itself, so new files there count from the next start of `securityd`. Apple publishes the source of its trust store, the certificates and the tool that writes these files, at `github.com/apple-oss-distributions/security_certificates`. The upgrade is made from the tag `security_certificates-55349.120.10`, whose store is version 2026040100.

| File                               | What the upgrade puts there                                                                                        |
| ---------------------------------- | ------------------------------------------------------------------------------------------------------------------ |
| `certsTable.data`                  | The 158 certificates of the tag's `certificates/roots`, each as two lengths, the certificate, and padding to eight |
| `certsIndex.data`                  | For each of them the SHA-1 of its subject, normalized the way iOS does it, and where its record starts             |
| `EVRoots.plist`                    | For each of 33 extended validation policies, which of 75 roots may anchor it                                       |
| `TrustedCTLogs.plist`              | The 57 certificate transparency logs Apple accepts, written the way its own script writes them                     |
| `AssetVersion.plist`, `Info.plist` | The version, which the chart reads                                                                                 |
| `/private/etc/ssl/cert.pem`        | 146 of the same roots as one bundle for OpenSSL, which had no certificates at all; this file is new                |

Against the store the device had, 68 roots stay, 90 are new and 121 go, and Apple has moved every one of the 121 to its `removed` folder. The lists of blocked and distrusted keys, the allow list, the escrow certificates and `TrustStore.html`, a printed list that nothing reads, are left as they were: Apple's source no longer carries them.

What this upgrade cannot do on iOS 9:

- Apple limits 11 of the 158, its own platform roots, to named uses of its own. The store of iOS 9 has no way to say that, so there they are trusted like any other root. They are left out of the bundle for OpenSSL, and so is the one certificate in the list that is not a root.
- The certificates in the user's own trust settings are not touched. The jailbreak's set-up put 32 there on the test device. Thirty are in the new list anyway; two, GeoTrust Primary Certification Authority and its G3, are not, and stay trusted until they are taken out there.
- Apple's secure connections stay at TLS 1.2 with the cipher suites of iOS 9. That code is inside the shared library cache.

`recipes/01-root-certificates/recipe.py` writes these files from the tag's `certificates`, `certificate_transparency` and `config` folders. `bundle-info.plist` beside it is the bundle's `Info.plist` as iOS 9.3.5 ships it, into which the recipe puts the new version. To move to a later trust store, change `TAG` and `SHA256` in the recipe, run `npm run build:patches`, and set `current` for Root certificates in `Dependencies.plist`.

Before its code was trusted it was made to write the device's old table again from the device's own certificates, which came out byte for byte the same. iOS's own function for a certificate's normalized subject gave the same hash for all 279 certificates involved, and the names written into `cert.pem` are the ones the `openssl` command prints for the same certificates.

### Upgrade 2: time zone data

`02-time-zone-data` takes the Time zone data row from 2016e to 2026f. It is data only: the recipe builds `zic` 2026f from tzcode for the build machine and compiles the rules there.

It writes 604 files, 728,210 bytes, to `/usr/share/zoneinfo.default`, which `/usr/share/zoneinfo` reaches through `/var/db/timezone/zoneinfo`, a link `tzinit` makes again at every start: the rules for 601 zone names, `zone.tab`, `iso3166.tab` and `+VERSION`, with the stock modes, 0644, and 0444 for the three text files. 590 names are the stock ones and 11 are new since 2016e, among them `Europe/Kyiv` and `America/Ciudad_Juarez`. The three stock names 2026f no longer has keep their 2016e meaning: `Canada/East-Saskatchewan` is written as `America/Regina`, `US/Pacific-New` as `America/Los_Angeles` and `posixrules` as `America/New_York`.

What the files had to be for iOS 9:

- The full form, which tz calls fat, without leap seconds or `backzone`, as the stock folder was. iOS 9's C library reads only the 32-bit part of a file, at most 370 transitions and 50 characters of abbreviations, and CoreFoundation at most 32 types; the recipe stops if a file holds more.
- Plain files. The stock folder held only regular files, 105 groups of hard links, and a manifest has no hard links, so a name that tz makes a link is written as a copy; a put-back returns copies too.

What stays is ICU's data file, `/usr/share/icu/icudt55l.dat`, with its own rules, 2016e. On iOS 9.3.5 CoreFoundation takes offsets, abbreviations and daylight saving from ICU by zone name, so Foundation and every app stay on 2016e and still cannot make the 11 new names; only the C library and what uses it, such as the shell's tools, logs and launchd's calendar jobs, move to 2026f. ICU 55 has no folder of its own for newer rules. `zic` and `zdump` belong to system-cmds, upgrade 22.

Its check, `checks/zones.sh`, requires the first line of `/usr/share/zoneinfo/+VERSION` to read 2026f, then runs `/bin/date -d @N +%z` under `TZ` for 12 zones and times; ten of the answers differ under 2016e. It took 0.28 seconds on the iPad. There iOS 9's own `localtime_r` read all 601 files at 176 instants each, and every answer matched the files' 64-bit data in offset, daylight saving and abbreviation; CoreFoundation accepted every name it accepted before.

What changes in use:

- For zones whose rules changed after 2016e, the shell's clock and the apps' clock can disagree.
- 222 of the stock names show another abbreviation at the same offset in `%Z`, such as -03 for BRT, as tz has written them since 2017.
- In the main form `Europe/Dublin`, `Africa/Casablanca` and `Africa/El_Aaiun` have negative daylight saving, and so do `Africa/Windhoek` for 1994 to 2017 and `Europe/Prague` for 1946 and 1947: `tm_isdst` is the other way round from 2016e, while the offsets are right.
- 50 names that had rules of their own in 2016e are links in 2026f and follow their target before 1970, and 11 of them in some years after it too, such as `WET` from 1970 to 1996.
- Programs that are running keep the rules they loaded until they start again; the restart that ends the trial brings them all to 2026f.

### Upgrade 3: zlib

`03-zlib` adds Fleet Finch's own zlib 1.4 as `/usr/lib/fleetfinch/libz.1.dylib`, 123,664 bytes, one file at its install name. The upgraded OpenSSH and dpkg link it.

Nothing is replaced. iOS keeps its zlib 1.2.5 inside the shared library cache, where no file can replace it, so Apple's programs and the old `dpkg-deb` go on using that one, and the zlib row of the second chart goes on showing it.

The recipe runs zlib's own `configure` for the device and takes the shared library. zlib needed no change for iOS 9. Its headers stay in the recipe's stage for the recipes of OpenSSH and dpkg, which compile against it, and are not shipped.

Its check loads the library and calls `zlibVersion`, which must say 1.4.

The upgraded OpenSSH and dpkg loaded it on the iPad in their own tests, before either was installed.

### Upgrade 4: OpenSSL

`04-openssl` takes the openssl row from 0.9.8zg-13 to 4.1.0: OpenSSL 4.1.0 as `/usr/bin/openssl`, Fleet Finch's own `libcrypto.4.dylib` and `libssl.4.dylib` in `/usr/lib/fleetfinch`, which OpenSSH 10.6 links, and a new `/private/etc/ssl/openssl.cnf`, 4 files, 5,329,315 bytes. `OPENSSLDIR` is `/private/etc/ssl`, so the command and the libraries find the `cert.pem` of upgrade 1 with no options, which is why it needs that upgrade.

The settings file is OpenSSL 4.1's own. The 0.9.8 one made 1024-bit RSA keys and SHA-1 signatures by default and wrote `$HOME/.rnd`; with the new one `openssl req -x509 -newkey rsa` made a 2048-bit key signed with SHA-256 and wrote no `.rnd` on the iPad. It is replaced only if it is the stock file. No 0.9.8 program that stays reads it: of the files on the device that name the 0.9.8 libraries, only the old `/usr/bin/openssl` loaded the settings.

What stays: the 0.9.8 `libcrypto` and `libssl` with their links, their ten engines, and `/usr/lib/ssl` with the old scripts in `misc`, for OpenSSH 6.7, which links them until upgrade 5. `c_rehash` and `CA.pl` are Perl scripts, and `openssl rehash` now does the work of `c_rehash`.

What iOS 9 needed:

- A Configure target of its own, `fleetfinch-ios-armv7` in `recipes/04-openssl/targets.conf`, with OpenSSL's ARM assembly turned on.
- `arm-xlate-ios32-armcap.patch` makes OpenSSL's assembly translator emit again, for 32-bit iOS, the pointer through which the assembly reads `OPENSSL_armcap_P`, without which LLVM refuses the assembly.
- `USE_ATOMIC_FALLBACKS`: iOS 9's compiler runtime has no `__atomic_is_lock_free`, so OpenSSL's atomic operations on integers take a lock; those on pointers, and reference counts, stay lock-free.
- `--with-rand-seed=devrandom`: libcrypto seeds from `/dev/urandom`, which it keeps open, because iOS 9's CommonCrypto random source hangs or crashes in a child forked after the parent used it, which broke every OpenSSH login. A forked child reseeds through the open descriptor, also inside the empty root where `sshd-auth` runs.
- `no-module`: the legacy provider is built into libcrypto, so nothing is loaded from disk, and `-provider legacy` still gives DES, RC2, RC4, Blowfish, CAST5, IDEA, SEED, MD4 and MDC2. MD2 is gone.

Its checks: `openssl version`; `OpenSSL_version` called in libcrypto; and `checks/openssl.sh`, which compares SHA-256 of `abc` and AES-128 of the FIPS 197 example with the published answers, verifies Let's Encrypt R13 against the default trust store at a fixed time, and draws two random numbers that must be 32 hex digits each and differ.

What changes in use: TLS connections from the iPad verified with the default trust store alone, and `c_hash` in `/usr/lib/ssl/misc` prints the subject hash of OpenSSL 1.0 and later, which differs from 0.9.8's. The upgrade adds 5.3 MB to the system volume.

### Upgrade 5: OpenSSH

`05-openssh` takes the openssh row from 6.7p1-13 to 10.6p2: 15 files, 6,147,180 bytes, and the link `/usr/bin/slogin` to `./ssh` made again. Its eleven programs replace the old ones at their paths: `ssh`, `scp`, `sftp`, `ssh-add`, `ssh-agent`, `ssh-keygen` and `ssh-keyscan` in `/usr/bin`, `sshd` in `/usr/sbin`, and `sftp-server`, `ssh-keysign` at mode 4711 and `ssh-pkcs11-helper` in `/usr/libexec`. `sshd-session` and `sshd-auth` come beside them in `/usr/libexec`, since `sshd` runs both for every connection. It also replaces `/private/etc/ssh/moduli` and, only if it is the stock file, `sshd_config`. The programs that use them link Fleet Finch's `libcrypto.4` and `libz.1`; `scp`, `sftp` and `sftp-server` link neither.

The new `sshd_config` is upstream's with the device's settings: only the RSA host key, which the clients already know, so they see no changed key; `PermitRootLogin yes`, which was 6.7's default and which the desktop app's password step at enrolment needs; both `authorized_keys` and `authorized_keys2`; `GatewayPorts clientspecified`, `X11Forwarding yes` and `UseDNS no`. The lines 10.6 no longer takes are gone: `Protocol 2`, the rsa1 and DSA host keys, and `UsePrivilegeSeparation no`, since privilege separation is no longer optional.

What stays: `sshd-keygen-wrapper`, the launch service and `ssh_config`, which work unchanged; the three host keys, of which 10.6 reads only the RSA one; and `/var/empty` and the `_sshd` user, which privilege separation now uses. It is built without PAM, as the old one ran, and without Kerberos and security keys; sessions are recorded in utmpx through `pututxline`, as 6.7 recorded them.

What iOS 9 needed:

- `closefrom-guarded.patch` makes `closefrom()` leave alone the descriptors that iOS's own libraries hold with a guard against closing; without it iOS killed `sshd` with `EXC_GUARD`.
- `rlimit-sandbox-cross.patch` lets `configure` assume, when it cannot run its test, that `select` works under a limit of descriptors, as it does here, so the `rlimit` sandbox can take the place of the Darwin one: iOS 9 has no `pure-computation` profile.
- It needs libcrypto seeded from `/dev/urandom` (upgrade 4): seeded by CommonCrypto, every login died after authentication.

Its checks: `ssh -V`; `sshd -t` on `/etc/ssh/sshd_config`; and `checks/login.sh`, which makes a throwaway key, starts `sshd -i` as launchd starts it, with the installed settings and two lines of its own in front, pins the device's RSA host key, logs in as root, runs a command and copies a file over sftp.

What changes in use:

- The host key is signed with `rsa-sha2-512` or `rsa-sha2-256` only, and finite-field Diffie-Hellman is off by default, so a client without `rsa-sha2` or elliptic-curve key exchange can no longer connect. The desktop app negotiates `mlkem768x25519-sha256`.
- For the few seconds of an install or a put-back the new `sshd` meets the old `sshd_config`: key logins work, and root password logins are refused.
- Each connection now starts four programs, the wrapper, `sshd`, `sshd-session` and `sshd-auth`, and the session's monitor ends with status 255, which launchd may log. Logins took 0.31 seconds, against 0.36 with the old `sshd`.

### Upgrade 6: ncurses

`06-ncurses` takes the ncurses row from 5.7-15 to 6.6: 10 files, 990,240 bytes, and 3 links. The wide-character libraries `libncursesw.6`, `libformw.6`, `libmenuw.6` and `libpanelw.6` go in `/usr/lib/fleetfinch`, and `clear`, `infocmp`, `tic`, `toe`, `tput` and `tset` replace the 5.7 programs in `/usr/bin`, with `captoinfo`, `infotocap` and `reset` made again as links.

What stays:

- The 5.7 libraries in `/usr/lib`, which `dselect` links until upgrade 19. `bash` and readline 6.0 use iOS's own ncurses 5.7 from the shared library cache until upgrades 7 and 8.
- The terminal descriptions in `/usr/share/terminfo`, which 6.6 reads as they are. `tic` 6.6 would write the 256-colour entries in a form neither 5.7 library reads, so the database is not compiled again.

What iOS 9 needed:

- `ttydev.diff`: the iOS 9.3 SDK has no `sys/ttydev.h`, so its 18 speed codes are written in its place, as the kernel's sources define them.
- It is built with `--disable-mixed-case`, so descriptions are found through the hex-named folders, `78/xterm` for `x/xterm`, as both 5.7 libraries on the device find them; all three read the same files, and an entry the new `tic` adds is found by all three.

Its checks: `curses_version` in `libncursesw.6` must say 6.6; `new_form`, `new_menu` and `new_panel` must be in their libraries; `infocmp -V`; and `tput -T xterm-256color colors` must print 256, which shows the database is found and read.

What changes in use:

- Through all three libraries on the device, every one of the 228 entries they can read gave the same capabilities, byte for byte.
- With a terminal, `clear` and `tput clear` pad vt100's sequence with NUL bytes. Without one, `tput init` and `tput reset` end with status 10, `reset` and `tset` with 10 instead of 1, and `tput clear` with `TERM=dumb` with 2 instead of 1.
- `reset` no longer clears tab stops on a terminal whose tabs are 8 apart, and no longer prints the erase and interrupt keys when they are the usual ones.
- An entry compiled on the device with a number above 32767 is written in the extended format, which the 5.7 libraries cannot read.

### Upgrade 7: readline

`07-readline` takes the readline row from 6.0-8 to 8.3: GNU readline 8.3 with its six official patches, as `libreadline.8.dylib` and `libhistory.8.dylib` in `/usr/lib/fleetfinch`, 2 files, 404,944 bytes. Both link only `libncursesw.6` of upgrade 6 and `libSystem`; `libhistory` names `libncursesw.6` without using it, as upstream builds it. Nothing on the device is replaced: the 6.0 libraries and their eight links in `/usr/lib` stay for the old bash, the only program that links them, until upgrade 8.

What iOS 9 needed, all of it in how it is built:

- `bash_cv_termcap_lib=libncursesw` and `SHLIB_LIBS=-lncursesw`, so that it does not rest on `-lncurses`, which readline's settings for Darwin name and which in the iOS SDK means iOS's own 5.7 in the shared library cache.
- Without upstream's `-undefined dynamic_lookup`, so that a symbol iOS 9 lacks fails the build, not the device.
- `ac_cv_func_chown_works=yes`: with the guess `configure` makes when it cannot run its test, a history file readline rewrote went to whoever ran it; on the iPad, root saving mobile's history left the file owned by root.
- `ac_cv_func_strcoll_works=yes`: with the guess, completions were sorted by their first byte as a signed number, so on the iPad a name beginning with é came first.
- `bash_cv_func_sigsetjmp=missing` and `bash_cv_wcwidth_broken=yes`, the answers the same tests gave when bash's build ran them on the iPad: `siglongjmp` does not restore the signal mask on iOS 9 armv7, and iOS's `wcwidth` fails readline's test of it.

Its checks: `rl_library_version`, read as a variable, must be 8.3, and `libhistory` must have `add_history`, `read_history` and `write_history`.

What changes in use: bracketed paste is on, as upstream has had it since 8.1, so each prompt is wrapped in `ESC[?2004h` and `ESC[?2004l`; `TERM=dumb` turns it off, and so does `set enable-bracketed-paste off` in an inputrc. The device has no `/etc/inputrc`, so readline runs on its defaults.

### Upgrade 8: bash

`08-bash` takes the bash row from 4.0.44-16 to 5.3.20: GNU bash 5.3 with its 20 official patches as `/bin/bash`, and `bashbug` 5.3.20 in `/usr/bin` at mode 0555, 2 files, 736,012 bytes. `/bin/sh` stays the link to bash, so every shell script on the device now runs on 5.3.20 in POSIX mode. It links readline 8.3 and ncursesw 6.6 of upgrades 7 and 6, and iOS's own `libiconv`. The old bash calls itself 4.0.40, although dpkg records it as 4.0.44-16.

What stays: the readline 6.0 libraries, and `/etc/profile` and `/etc/profile.d/terminal.sh`, which login shells read as before. Loadable builtins, headers and manual pages are not shipped.

What iOS 9 needed:

- Answers for `configure` measured on the iPad, by running its own 31 test programs there, in place of the guesses it makes when it cannot: no `/dev/fd` and no `/dev/stdin`, where the build machine said both exist, which would have broken redirections to `/dev/stderr` and process substitution; a wait status offset of 8; `sigsetjmp` taken as missing, since `siglongjmp` does not restore the signal mask on iOS 9 armv7; and `strcoll`, `mktime`, `getcwd`, named pipes and the rest as the device answered.
- Here-documents use the device's own pipe size, 65,536 bytes.
- `fifo-open.diff`, a change of Fleet Finch's own, blocks `SIGCHLD` while bash opens a file for a redirection or for `.`: on iOS a reader waiting to open a FIFO gets `EINTR` when the writing child ends, and the data is lost, so `cmd < <(fast command)` hung. The old bash fails the same way. With the patch, 160 rounds of four such forms passed on the iPad.

Its checks: `bash --version`; `/bin/sh -c` with a small POSIX script that must report bash 5.3.20 in POSIX mode; and `checks/wrapper.sh`, which runs a copy of the pattern of `sshd-keygen-wrapper` with stand-ins for `ssh-keygen` and `sshd`, once through `#!/bin/sh` and once through `/bin/bash`.

What changes in use, all of it bash 5's:

- `&` in the replacement of `${v/p/r}` stands for the match, and `.*` no longer matches `.` and `..`. A scan of the 26 shell scripts on the device and of every script of the upgrades and the desktop app found none whose result changes.
- In POSIX mode `VAR=x func` no longer keeps `VAR` after the call, `.` of a missing file ends a shell that is not interactive, and an expansion error is fatal.
- Redirections to `/dev/stdin`, `/dev/stdout`, `/dev/stderr` and `/dev/fd/N` work through bash's own emulation, where the old bash failed.
- `MACHTYPE` is `arm-apple-darwin` and `OSTYPE` is `darwin`, without the 9.

### Upgrade 9: bzip2

`09-bzip2` takes the bzip2 row from 1.0.5-8 to 1.0.8: `libbz2.1.0.dylib` 1.0.8 in `/usr/lib/fleetfinch` first, then `/bin/bzip2`, which links it, and `/bin/bzip2recover`, 3 files, 225,632 bytes, with `bunzip2` and `bzcat` made again as links to `bzip2`. The upgraded dpkg links the same library. Upstream's Makefile only compiles; the recipe links the library and the programs itself, and the library exports the same 35 `BZ2_` functions as iOS's own.

What stays: iOS's libbz2 1.0.6 in the shared library cache, which Apple's programs and the old `dpkg-deb` go on using, and the links `/usr/lib/libbz2.dylib` and `libbz2.1.0.5.dylib` to it. That copy is still open to CVE-2019-12900 and cannot be replaced. The old package had no `bzgrep`, `bzmore` or `bzdiff`, and none is added.

What iOS 9 needed: `bzip2recover-format.patch` prints the positions of the blocks with `%llu` instead of `%Lu`, which Darwin's `printf` ignores for integers, so that `bzip2recover` no longer gives the end of every block as 0. The files it recovered were right before too.

Its checks: `BZ2_bzlibVersion` must say 1.0.8; `bzip2 --help` must print `Version 1.0.8`, a text that comes from the library, so it shows the new library is the one loaded (`--version` would go on to compress its input); `bzip2recover` with no arguments must end with status 1 and print its version; and `checks/round-trip.sh` compresses the upgrade's own files, tests them with `bunzip2 -t`, reads them back with `bzcat` and compares.

What changes in use: `bzip2 -tq` on a damaged file ends with status 2, where the old one ended with 0, a fix upstream made in 1.0.7. Output at `-9` was byte for byte the old program's.

### Upgrade 10: XZ Utils

`10-xz` takes the lzma row from LZMA Utils 4.32.7-5 to XZ Utils 5.8.4: 8 files, 477,717 bytes, and 15 links. `liblzma.5.dylib` 5.8.4, with threads, goes in `/usr/lib/fleetfinch` for these programs and the upgraded dpkg. In `/usr/bin`, `lzmadec` and `lzmainfo` are replaced, `lzma`, `unlzma` and `lzcat` become links to `xz`, and the old scripts `lzdiff`, `lzgrep` and `lzmore` become links to `xzdiff`, `xzgrep` and `xzmore`, with `lzcmp`, `lzegrep`, `lzfgrep` and `lzless` pointed at them. New beside them are `xz`, `xzdec`, `xzdiff`, `xzgrep` and `xzmore`, and the links `unxz`, `xzcat`, `xzcmp`, `xzegrep` and `xzfgrep`. `xzless` is not shipped; `lzless` pages through `xzmore`, as it paged through `lzmore` before.

What stays: `liblzmadec` and its links in `/usr/lib`, which nothing links once this upgrade is in, and iOS's liblzma 5.0.5 in the shared library cache for Apple's programs. The old `lzmadec` and `lzmainfo` could not run on iOS 9.3.5 at all.

What iOS 9 needed: `scripts-without-expr.patch` makes `xzdiff` and `xzgrep` split names and options with the shell's own parameter expansion instead of `expr`, which the device did not have until upgrade 13; without it `xzdiff` given one file, and `xzgrep` given options run together, such as `-il`, failed. The scripts start with `#!/bin/sh` whatever shell the build machine has, and `configure` found no `clock_gettime` or `futimens` in the iOS 9.3 SDK and uses `gettimeofday` and `futimes`.

Its checks: `lzma_version_string` must say 5.8.4; `xz --version`; and `checks/round-trip.sh`, which compresses and tests with `xz`, `xzdec`, `lzma -c` and `lzma -dc` as the old `dpkg-deb` runs it, `lzmadec` and `lzmainfo`, and compares each result.

What changes in use: `xz` compresses at `-6` with threads by default. On the 512 MB iPad 2 that wants about 166 MiB, past the soft limit of 126 MiB, so `xz` falls back to one thread; `-9` would want about 674 MiB, and unpacking a `-6` file takes 9 MiB. Files the iPad made were byte for byte what xz 5.8.1 makes elsewhere, and the old `lzma` read what the new one wrote.

### Upgrade 11: gzip

`11-gzip` takes the gzip row from 1.6-7 to 1.15: `/bin/gzip`, which links only `libSystem`, and beside it in `/bin` the 13 scripts the old package had, `gunzip`, `uncompress`, `zcat`, `zcmp`, `zdiff`, `zegrep`, `zfgrep`, `zforce`, `zgrep`, `zless`, `zmore`, `znew` and `gzexe`: 14 files, 163,882 bytes, all of the old package. `uncompress` was a hard link to `gunzip` and is now a copy, since a manifest has no hard links. iOS has no gzip of its own; on the device `tar -z` is what runs `/bin/gzip`, and `dpkg-deb` unpacks `.gz` members with zlib.

The source needed no change. The scripts start with `#!/bin/sh`, find `gzip` on the `PATH` and run grep as `/bin/grep`, where the device has it, and `zless` is built whether or not the build machine has `less`.

The manifest places `zcmp` before `zdiff`, and `zegrep` and `zfgrep` before `zgrep`, since the old ones pass the scripts they call an option the new ones refuse; a put-back runs the other way, so an old script never calls a new one.

Its checks: `gzip --version`, and `checks/round-trip.sh`, which compresses a small text with `-9 -n`, tests it, unpacks it and compares it, sends it through `gzip -c | zcat`, and reads a fixed stream made elsewhere by gzip 1.13.

What changes in use:

- `GZIP` in the environment is ignored except for `-1` to `-9`, `--rsyncable` and `--synchronous`, as since 1.14. Nothing on the device sets it.
- `zgrep -l` and `zgrep -L` end with grep's status, 0 where the old ones gave 1.
- Some uses need tools the device did not have: `zgrep -in`, `zdiff` and `zcmp` given one file, `znew -K`, programs packed by `gzexe` and `gzexe -d` need `expr`, `wc`, `tail` or `basename`, and `zless` and `zmore` need a pager. They work once upgrades 13 and 25 are in, and without them fail exactly as the old scripts did.
- With `-9 -n` the output was byte for byte gzip 1.6's.

### Upgrade 12: tar

`12-tar` takes the tar row from 1.29-10 to 1.35: `/bin/tar`, where the link `/usr/bin/tar` still points, and `/usr/libexec/rmt`, 2 files, 483,248 bytes, all the old package had. `tar` links `libSystem` and iOS's own `libiconv`, `rmt` only `libSystem`. It still runs the compressors by name from the `PATH`, and `/bin/sh` for `-I` and `--to-command`.

What iOS 9 needed:

- `link-iconv.patch` adds `libiconv` to tar's link line, without which 1.35 does not link on Darwin; upstream's next test release does the same.
- `--disable-year2038`: `time_t` is 32 bits on armv7 iOS, as it was for 1.29, so dates after 2038-01-19 cannot be stored.
- `rmt` is built by asking for it, since `configure` leaves it out without `sys/mtio.h`, which the iOS SDK lacks. It opens, reads, writes and seeks as before, and answers tape commands with "Operation not supported".
- The remote shell is `/usr/bin/ssh`, since `/usr/bin/rsh`, the old default, is not on the device.

Its checks: `tar --version`, `rmt --version`, and `checks/round-trip.sh`, which archives a folder with modes, a hard link and a symbolic link, lists it, copies it through a pipe with the `tar` on the `PATH` as the desktop app does, unpacks it with `dpkg-deb`'s own command line, `tar -xmf - --warning=no-timestamp`, and makes and unpacks a `.tar.gz`, comparing each copy; the hard link is checked by the inode numbers `ls -i` gives. It leaves out `-j` and `-J`, so that a fault in a compressor's own upgrade cannot put tar back.

What changes in use:

- A name such as `host:file` whose host resolves now opens an SSH connection as the caller, where the old tar failed at once. `--force-local` or a leading `./` avoids it, as before.
- Since 1.30 creating an archive ends with status 2 when options such as `--exclude`, `-C` or `-T` come after the file names, and members named with `..` are skipped when unpacking; since 1.33 a `-T` list takes only options that select files; absolute names bring one more notice on standard error.
- 1.35's archive of a tree was byte for byte 1.29's, and each read the other's.

### Upgrade 13: coreutils

`13-coreutils` takes the coreutils-bin row from 8.12-9 to 9.12, each program a file of its own: 102 files, 11,628,864 bytes, all linking only `libSystem`, and `printf` iOS's own `libiconv` as well. It replaces the 29 programs coreutils-bin left on the device: `cat`, `chgrp`, `chmod`, `chown`, `cp`, `date`, `dd`, `dir`, `echo`, `false`, `kill`, `ln`, `ls`, `mkdir`, `mknod`, `mktemp`, `mv`, `pwd`, `readlink`, `rm`, `rmdir`, `sleep`, `stty`, `touch`, `true`, `uname` and `vdir` in `/bin`, and `df` and `dirname` in `/usr/bin`. It adds the 73 the device never had, 8,222,784 bytes of them: `[`, `expr`, `hostname`, `link`, `test` and `unlink` in `/bin`, where macOS keeps them, and the rest in `/usr/bin`, among them `tail`, `wc`, `basename`, `sort`, `cut`, `id` and `md5sum`, which, with `expr`, the shipped scripts call; the manifest's `about` names all 73.

Left out are `chcon` and `runcon`, which need SELinux; `stdbuf`, which works by loading a library into the program it runs; `chroot`, since iOS 9's dyld cannot map the shared library cache under a changed root, and every program started there stopped with status 133; and `arch` and `sync`, which system-cmds has. The setuid `/bin/su` of 8.12 stays, since coreutils no longer has one, and so does `/bin/df`, which no package owns and which `/usr/bin/df` comes before on every `PATH` in use.

What iOS 9 needed:

- `uname-hardware-platform.patch` makes `uname -i` print the board name from `hw.model` again, so that `uname -a` reads as 8.12 printed it.
- Answers for gnulib's tests that `configure` cannot run when it cross-compiles, each one from gnulib's own test program run on the iPad: `utimes` works, where with the guess `touch -` failed with "Function not implemented"; `fcntl.h` is sound, where `dd` refused `iflag=nofollow`; `fchmodat` works, where `chmod -h` on a link did nothing; and three answers about `getcwd`, where `pwd -P`, `realpath` and `readlink -f` failed for mobile below a folder it may not read.
- `df` uses `statfs`, which suits Darwin; without that answer `configure` quietly leaves `df` out.
- `--disable-year2038`: dates after 2038-01-19 03:14:07 UTC are refused, as 8.12 refused them.

Its checks: `ls --version`; `checks/everyday.sh`, which asks the 101 programs that answer `--version` for it, checks `test` by what it does, and runs the commands the device and the desktop app use, such as the `ls -ln` format, `df -k / /private/var` and the steps on `authorized_keys`; and `checks/scripting.sh`, which calls the most used of the new programs by their full paths. Its `nice` test expects the starting niceness plus 5, so it passes at whatever niceness it is started. They took 2 to 4 and 5 to 6 seconds on the iPad.

What changes in use:

- `ls` on a terminal quotes names with spaces or bytes outside ASCII, as upstream has since 8.25; `ls -N` or `QUOTING_STYLE=literal` gives the old look. A newline in a name shows as `?`, also in a pipe.
- Messages quote as `'x'` and begin with the bare program name; `df` leaves out `devfs` unless given `-a`; `stty` calls `^O` "discard".
- `date -I` with a time prints `+00:00`; `mv` of a hard link onto its twin is refused; `ln` follows links by default, as BSD `ln` does.
- The gzip scripts' `zgrep -in`, `zdiff` and `zcmp` given one file, `znew -K` and `gzexe` work now, and `dpkg-maintscript-helper` has the `md5sum` that its `rm_conffile` and `mv_conffile` call.

### Upgrade 14: sed

`14-sed` takes the sed row from 4.1.5-8 to 4.10: GNU sed 4.10 at `/bin/sed`, 193,936 bytes, the only file the old package had. It links only `libSystem`, where the old one also linked iOS's `libiconv` and `libgcc_s`. It is built without translations and without ACLs, extended attributes or SELinux, so `sed -i` keeps a file's owner, mode and setuid bit but not an ACL, as 4.1.5 did. The source needed no change; gnulib stands in for `clock_gettime` and `mkostemp`, which came with iOS 10, and brings its own regular expressions.

Its checks: `sed --version`; `sed -n -E` with groups and back-references through `/bin/sh`, on input that does not already hold the answer; and `checks/in-place.sh`, which edits with `-i.old` and compares the result and the backup, checks that mode 0750 is kept, runs `-i -n` with a range, checks that no temporary file is left behind, and runs `-E` with `$!N` and a newline in the pattern.

What changes in use, all of it upstream's:

- Messages quote as `'x'`, and `--version` prints `(GNU sed) 4.10`.
- With `-i` and `-s` the hold space starts empty for each file.
- A class such as `[:alpha:]` outside brackets is an error (status 4), an unknown option ends with 1 instead of 4, `\x26` in a replacement is a literal `&`, and `--posix` turns `\+` off. `F` is new and `L` is gone.
- The device has no locale data, so sed works in the C locale, as before.

In 126 comparisons on the iPad, the sed commands of every script on the device, and of the scripts of the gzip, XZ and findutils upgrades, gave the same results with both versions, and 4.10 was 2 to 9 times faster on a file shaped like the system log.

### Upgrade 15: grep

`15-grep` takes the grep row from 2.5.4-3 to 3.12: `/bin/grep`, 212,160 bytes, linking only `libSystem`, and `/bin/egrep` and `/bin/fgrep`, which were programs of their own and are now 33-byte scripts that run `/bin/grep -E` and `/bin/grep -F`: 3 files, 212,226 bytes, all of the old package. Like the old grep it has no Perl regular expressions and no translations.

What iOS 9 needed:

- `stackvma-without-macos-headers.patch` drops two headers from gnulib's stack-overflow handler, `libc.h` and `nlist.h`, which the iOS 9.3 SDK lacks and from which it uses nothing.
- `egrep-without-warning.patch` makes the scripts run `/bin/grep` by its path, whatever `PATH` the caller has, and without the warning upstream's scripts print.

Its checks: `grep --version`; an `egrep` pattern with alternation through `/bin/sh`; and `checks/options.sh`, which makes 24 calls of grep, egrep and fgrep, among them the desktop app's `grep -qxF` and `grep -vF` on keys, each with nothing on standard error.

What changes in use, all of it upstream's:

- "Binary file X matches" goes to standard error as `grep: X: binary file matches`, and `grep -c ''` counts the pieces between NUL bytes of a binary file; `grep -a -c ''` counts its lines.
- A folder among the files named is an error with status 2, also when another file matches; the old grep passed over it.
- `-r` no longer follows links inside the tree, as `-R` does, and `-r` with no file searches the current folder.
- Among several `-F` patterns an empty one matches every line, where the old grep ignored it. The desktop app's `grep -vF`, which revokes keys, would empty `authorized_keys` if a key it passed were empty; the keys come from trimmed `.pub` files.
- Stray backslashes draw a warning, messages begin with `grep:`, `-v -c ''` prints nothing where the old grep printed 0, and `-u` and `GREP_OPTIONS` are gone. `egrep` and `fgrep` start `/bin/sh` first, about 10 ms more.

### Upgrade 16: findutils

`16-findutils` takes the findutils row from 4.2.33-7 to 4.11.0: `find`, `xargs`, `locate` and `updatedb` in `/usr/bin` and `frcode` in `/usr/libexec`, 5 files, 618,445 bytes, with `updatedb` last, after the programs it runs. They link only `libSystem`. `updatedb` writes its LOCATE02 database to `/var/cache/findutils/locatedb`, as before. `/usr/libexec/code` and `bigram` stay; findutils no longer has them, and nothing uses them.

What iOS 9 needed:

- `updatedb-without-sort.patch`: while `/usr/bin/sort` is missing, `updatedb` passes `find -print0` through `/bin/cat` to `frcode -0`, which needs no sorted input. Before, the old and the new `updatedb` alike printed that `sort` was missing, ended with status 0 and wrote an empty database; no database had ever been made on the device.
- `SORT_SUPPORTS_Z=true`, which a cross build cannot find out: once upgrade 13 has put `sort` in `/usr/bin`, `updatedb` sorts with `sort -z`, so a name holding a newline is not split in two.

Its checks: `find --version`; `find /tmp -maxdepth 0 -printf '%y%Y %p %l\n'`, which must print `ld /tmp private/var/tmp`; and `checks/walk.sh`, which checks all five versions and, in a folder under `/tmp`, `-printf`, depths, `-H`, tests of name, type, permissions and path, `-exec` with `;` and `+`, `-newer`, `-print0` with `xargs -0` over names holding a space and a newline, `xargs -n`, `-I` and `-0 -n1 sh -c`, `-xdev` against the `/private/var` mount, and `updatedb` with `locate`.

What changes in use, all of it upstream's:

- `-mount` now leaves out mount points (POSIX 2024), `-perm +MODE` is gone (`-perm /MODE`), `-execdir` and `-okdir` refuse `{}` as the command, and operators written with a dash, such as `-!`, draw a warning.
- `-printf`'s `%t`, `%a` and `%c` and its seconds and epoch fields print ten digits of fraction, and `%k`, `%b` and `-ls` give a link the space it takes, where 4.2.33 gave 0.
- `updatedb` separates names with NUL, sets `LC_ALL=C`, also prunes `/proc` and a few network file systems, and has no `--old-format`. With no options it walks all of `/`, `/private/var` included, as the old one meant to.
- `locate` with no database prints nothing, and given a missing one with `-d` it ends with 0. `xargs` recovers from "Argument list too long", which the old one could not.

A listing of the whole system volume, 58,669 entries, was byte for byte the old `find`'s.

### Upgrade 17: diffutils

`17-diffutils` takes the diffutils row from 2.8.1-6 to 3.12: `cmp`, `diff`, `diff3` and `sdiff` in `/usr/bin`, the four programs the old package had, 4 files, 432,736 bytes, linking only `libSystem` and built without translations. `diff3` and `sdiff` run `/usr/bin/diff` by its path, where the old ones took the first `diff` on the `PATH`. As before, `diff -l` looks for `/usr/bin/pr` and `sdiff`'s `e` command for `ed`, which the device does not have.

What iOS 9 needed, and what 3.12 got wrong:

- `stackvma-without-macos-headers.patch` is the same as grep's.
- `gl_cv_func_strcasecmp_works` is set to the answer its test would guess on Darwin, since the test stops a cross build.
- `cmp-l-exit-status.patch`: `cmp -l` ended with 0, "same", for files whose differences all came before the last block it read; upstream fixed this after 3.12.
- `diff-n-missing-first-file.patch`: with `-N` and a missing first file, 3.12 never looked at the second, so `diff -ruN missing dir` failed with "Is a directory" and `diff -Nu missing file` gave the file the time 0, which `patch` takes for a file that is absent.
- `diff3-x-brackets.patch`: `diff3 -X` brackets conflicts again, as its manual says and 2.8.1 did; an upstream change in 2021 had lost it.
- The recipe touches the manual pages after patching, so that the build does not make them again by running the build machine's own `diff`.

Its checks: `diff --version`; `cmp` of `/usr/bin/cmp` with itself; and `checks/compare.sh`, which with `LC_ALL=C`, `TZ=UTC0` and fixed file times checks the exact output and the statuses 0, 1 and 2 of all four programs, `diff -Nu` as dpkg runs it, `diff -r` and `-q`, and `diff3 -m` and `sdiff` under `PATH=/nowhere`, which shows that they run `/usr/bin/diff` by its path. It took 1.6 to 2.4 seconds on the iPad.

What changes in use, all of it upstream's:

- Binary files that differ make `diff` and `sdiff` end with 1 instead of 2.
- Messages begin with `diff:` or `cmp:` and quote as `'x'`, and `cmp`'s lines about the end of a file give the byte number.
- `diff -l` without `pr` ends with 2 and a message, where it ended with 127; `-NUM` is accepted.
- The new `diff3` needs the new `diff`, since it passes `---no-directory`; all four go in, and come back, together.

### Upgrade 18: debianutils

`18-debianutils` takes the debianutils row from 3.3.3ubuntu1-1p to 5.24: `/bin/run-parts`, 53,472 bytes, linking only `libSystem`, the only file the old package had; the old program calls itself 3.4.3. Nothing else of debianutils is added, and `/usr/bin/which` comes from shell-cmds, not from here. Nothing on the device calls `run-parts` today.

Debian's archive of it has no `configure` script, so the recipe makes one with `autoreconf -f -i`, as Debian's own build does, and builds only `run-parts`. The source needed no change.

Its checks: `run-parts --version`, and `checks/parts.sh`, which checks the exact output of `--test`, `--list`, a run with arguments and `--report --reverse` over five parts, then adds a part that exits with 3 and requires `run-parts` to end with 3 and report it. The old `run-parts` fails it, ending with 1.

What changes in use, all of it upstream's:

- It takes several folders and merges their parts by name, the first folder's file winning.
- A missing folder ends with 0 and no message, where the old one printed an error and ended with 1; a broken link is passed over silently; and it ends with the status of the last part that failed instead of 1.
- `--lsbsysinit` accepts names with an underscore, `--help` and `--version` print on standard output, and `--stdin`, `--debug`, `-A` and `-B` are new. `--stdin` writes its copy to `/tmp/run-parts.stdin.XXXXXX`, whatever `TMPDIR` says.

### Upgrade 19: dpkg

`19-dpkg` takes the dpkg row from 1.18.10-12 to 1.23.12: `dpkg`, `dpkg-deb`, `dpkg-query`, `dpkg-split`, `dpkg-divert`, `dpkg-statoverride`, `dpkg-trigger`, `update-alternatives`, `dselect` and `dpkg-maintscript-helper` in `/usr/bin`, and before them, since the new helper needs them, `/usr/bin/dpkg-realpath` and `/usr/share/dpkg/sh/dpkg-error.sh`: 12 files, 1,408,859 bytes. Every program links Fleet Finch's `libz`, `libbz2` and `liblzma`, and `dselect` also `libncursesw.6`, which is why it needs those four upgrades; libmd 1.3.0 is linked in for MD5. It still names the architecture `iphoneos-arm`.

What stays: the records in `/var/lib/dpkg`, which 1.23.12 reads and writes in the same format, the old tables in `/usr/share/dpkg`, which only dpkg's Perl tools read, and `/etc/dpkg`. Not shipped: `start-stop-daemon`, the Perl tools, manual pages and translations. The helper never uses dpkg to install or put back an upgrade, so a broken dpkg cannot stop its own put-back.

What iOS 9 and the device needed:

- `iphoneos-arm.diff` names Darwin on ARM `iphoneos-arm`, as 1.18.10, every record on the device and Fleet Finch's own packages name it.
- `extrainst.diff` runs a package's `extrainst_` script after unpacking, with `install`, or `upgrade` and the old version, as Cydia's dpkg did; on the iPad a test package's scripts ran in the same order with the same arguments under the old and the new dpkg.
- `no-dyld-cache-check.diff` stops dpkg requiring `update_dyld_shared_cache` on the `PATH`, which iOS does not have.
- `proc-pidpath.diff` declares `proc_pidpath`, since the SDK lacks `libproc.h`, and gives it a buffer of `PATH_MAX`; dpkg uses it only to name the process that holds the lock.
- `negative-ids.diff` reads user and group numbers as signed: iOS's C library has no `fgetpwent` or `fgetgrent`, and dpkg's own reader turned `nobody` (-2) and `nogroup` (-1) into 0, root's number.
- `no-basename.diff` makes `dpkg-error.sh` name its program with the shell's `${0##*/}`, since the device had no `basename`; the old helper ended with status 127 on every command for want of it.
- `no-realpath.diff` makes `dpkg-maintscript-helper` resolve `DPKG_ROOT` with `cd -P` and `pwd -P`, since the device had no `realpath`.
- `unused-colours.diff` removes the 19 colour variables of `dpkg-error.sh` that nothing shipped uses, which shellcheck flagged.

Its checks: `--version` of each of the 11 programs, which must start with their libraries, and the helper must find `dpkg-error.sh`; `dpkg --print-architecture`; and `checks/install.sh`, which reads the real records once with `dpkg-query -W` and then, in a fresh database and root under `/tmp`, installs version 1.0 of a test package that ships in `checks/`, upgrades it to 2.0, verifies it, removes it and purges it, with members compressed by gzip, xz and bzip2, checking each step and the order of its maintainer scripts. It took 2 to 4 seconds on the iPad.

What changes in use: on copies of the device's records, `dpkg-query` printed exactly what 1.18.10 printed for every query the desktop app and the helper make, with and without Cydia's set-aside records. The lock message now reads "... lock was locked by ... process with pid N", which the desktop app recognises as well as the old one, and dpkg makes `/var/lib/dpkg/lock-frontend` the first time it changes anything. The headers of `dpkg -l` and `dpkg-deb -I` are worded differently, and packages compressed with zstd still cannot be read. Once it is installed, `com.fleetfinch.base` provides `dpkg (= 1.23.12)` (Bundled upgrades), so a package that asks for a newer dpkg installs.

### Upgrade 20: OpenPAM

`20-openpam` takes the pam row from pam 32.1-4 to OpenPAM 35, Apple's successor to it: `libpam.2.dylib` in `/usr/lib/fleetfinch`, built from the same 42 sources as Apple's own library, OpenPAM's own `pam_deny` and `pam_permit` as `/usr/lib/pam/pam_deny.so.2` and `pam_permit.so.2`, and a rewritten `/private/etc/pam.d/login`: 4 files, 143,332 bytes. A policy that names `pam_x.so` makes the library load `/usr/lib/pam/pam_x.so.2`, never the old `pam_x.so`.

The login policy had to change. The old one, in Linux-PAM's form, let `pam_unix` succeed alone and then required `pam_deny`; OpenPAM runs the whole chain again when it sets credentials and treats "sufficient" as "optional" there, so every login with the right password would have failed at that step. The new one is `auth required pam_nologin`, `auth required pam_unix`, `account required pam_permit`, `password required pam_deny` and `session required pam_uwtmp`. On the iPad, with a stand-in user, it let the right password in and refused a wrong one with the new library and with the old libpam.1 alike. It replaces the file only if that is the stock one. The other policies stay in the old form, since nothing uses them with the new library.

What stays: libpam.1 of pam 32.1 with its links and its nine modules, and the other seven policies, for the old `login`, the only program that links them, until upgrade 22.

What iOS 9 needed: `ios9.diff` keeps the library from asking dyld's shared cache for a module first, which takes a call from iOS 14, from trying to switch off library validation, which takes a private call, from falling back to macOS's built-in policies, which need `fmemopen` from iOS 11, and from falling back from `pam_x.so.2` to the old `pam_x.so`, whose modules are bound to libpam.1 and call functions libpam.2 does not have. It is built without Apple's support for managed policy files, so `/etc/pam.d` is the first place it reads.

Its checks load the library and both modules and find `pam_start` and `pam_sm_authenticate`; the library has no version string to ask for.

What changes in use: nothing until a program links libpam.2. A module the library cannot find makes `pam_start` fail with `PAM_SYSTEM_ERR`, refusing rather than allowing.

### Upgrade 21: pam-modules

`21-pam-modules` takes the pam-modules row from 36.1-5 to 217.100.6: the old set of modules built for libpam.2 as `pam_x.so.2` in `/usr/lib/pam`, beside the old `pam_x.so`, 7 files, 477,504 bytes. `pam_launchd`, `pam_nologin`, `pam_rootok` and `pam_uwtmp` come from pam_modules 217.100.6. That release no longer has `pam_unix`, `pam_wheel` or `pam_securetty`, so they come from the releases the device's old modules were built from: `pam_unix` from pam_modules 36.1, and `pam_wheel` and `pam_securetty` from pam 32.1. `pam_deny` and `pam_permit` come with upgrade 20. The other modules of 217.100.6 are not built: nothing on the device names them, and most need frameworks of macOS.

What it needed:

- `pam_modules.diff` gives `pam_launchd` the five launchd declarations it uses from the recipe's own `launchd.h`, since the SDK has none of their headers, and makes `pam_nologin`, which 217.100.6 made a module of the account step only, answer in the auth step again, as the old one did and as the device's policies use it.
- `pam_unix.diff` makes 36.1's `pam_unix` ask for the password through OpenPAM's calls and keep its old behaviour: `try_first_pass`, `nullok`, a password prompt for a user that does not exist, and the expiry checks.
- `pam.diff` builds `pam_wheel` and `pam_securetty` against OpenPAM's headers and stops `pam_wheel` writing past its list on a sixth `group=` option, which it now ignores, and freeing the wrong entries.

Its checks load each module and find its `pam_sm_authenticate`, or `pam_sm_open_session` for `pam_launchd` and `pam_uwtmp`.

What changes in use: nothing until a program uses libpam.2. With a stand-in user and the real policies on the iPad, `su` through `pam_wheel` refused mobile becoming root, as the old policy did, since mobile is in neither `admin` nor `wheel`. `pam_launchd` is shipped to keep the set whole; no policy names it, and its path as root was not run.

### Upgrade 22: system-cmds

`22-system-cmds` takes the system-cmds row from 433.8-14 to 1042.120.1: 21 of the old package's programs at the paths it left them, 21 files, 1,080,016 bytes. They are `/bin/sync`; `/sbin/dmesg`, `nologin` and `reboot`, which `/sbin/halt` still reaches; `/usr/bin/arch`, `getconf`, `getty`, `hostinfo`, `login`, `pagesize` and `passwd`; and `/usr/sbin/ac`, `accton`, `iostat`, `mkfile`, `pwd_mkdb`, `sysctl`, `vifs`, `vipw`, `zdump` and `zic`. `login` and `passwd` stay setuid root, mode 4755. `login` links the OpenPAM of upgrade 20 and reads `/etc/pam.d/login` with the modules of upgrade 21, so it needs both. `nologin` is now a program where it was a script, and it and `pagesize` belong to root, where the old ones belonged to uid 12270, a leftover of the machine the old package was built on.

What stays: `/usr/sbin/update`, which the new release does not have; `/sbin/dynamic_pager`, which in the new release is another program; and the links `chfn` and `chsh`, which point at a `chpass` the device never had.

What iOS 9 needed:

- Each program is compiled as Apple's Xcode project compiles it, with `-Werror=implicit-function-declaration`, so that a call iOS 9 lacks fails the build. Twelve headers of the iOS 9 era that the SDK lacks are copied unchanged from Apple's sources into `recipes/22-system-cmds/include`.
- `ios9.diff` makes nine small changes: `arch` uses the calls iOS 9 has for its search path and preferred architecture and drops `arm64e` and `arm64_32`, `iostat` uses `IOMasterPort`, `reboot` keeps the old program's `reboot2()` call to launchd, `vipw` uses `mkstemp`, `pwd_mkdb` reads uid and gid -2 correctly on 32 bits, `login` always uses the `login` policy, where upstream switches to `login.term`, which the device does not have, for `login -f`, and `ac`, `dmesg` and `passwd` lose or replace headers the SDK lacks.
- `passwd-location.diff` makes `passwd -l FILE` act with the caller's own rights, as the old `passwd` did; upstream's would rewrite the named file as root for any user.
- `zic` writes the full form by default, since tzcode 2022g writes the slim one, which iOS 9's C library cannot read.

Its checks: `sysctl -n kern.ostype`, and `sysctl -n kern.boottime` in the form scripts read; `arch`; `login` with no arguments, which must print `login: ` and end with 0, showing that it starts with libpam.2; `passwd -i none`, which must refuse; and `checks/programs.sh`, which compares `pagesize`, `getconf PAGESIZE` and `sysctl hw.pagesize`, runs `hostinfo`, `dmesg`, `iostat` and `mkfile`, and has `zic` compile a zone that `zdump` reads back.

What changes in use:

- `passwd` changes only `/etc/master.passwd`, where the old one also rewrote `/etc/passwd`, and after a change it prints Apple's macOS warning about the keychain.
- `sysctl -a` lists 797 values as `name: value`, where the old one printed `name = value` and stopped at `kern.exec`; `hw.availcpu` is gone, and `hw.activecpu` gives the same value.
- `nologin` writes a line to the system log for each attempt.

`halt`, `vifs`, `accton` and a real login were not run. `reboot` and `sync` made the last restart of the tests on 2026-11-30.

### Upgrade 23: shell-cmds

`23-shell-cmds` takes the shell-cmds row from 118-7 to 329: `killall`, `renice`, `script`, `time` and `which` in `/usr/bin`, the five programs the old package left on the device, 5 files, 259,360 bytes, linking only `libSystem`.

What iOS 9 needed: `ios9.diff` drops from `killall` a header the SDK lacks and it does not use, and changes three things in `time`: it measures real time as Apple's `CLOCK_MONOTONIC` does, as the time of day less the time the system started, since iOS 9 has no `clock_gettime`; its `-l` leaves out the instruction, cycle and peak memory counts, which iOS 9's kernel does not keep; and the file of its `-o` is closed in the command it times, since iOS 9's `fopen` ignores the `e` flag. Time asleep counts, and setting the clock while a command runs can move its real time by up to a second.

Its checks: `which sh` must print `/bin/sh`; `killall -l`; and `checks/programs.sh`, which starts a throwaway process named `fleetfinch-sleeper-PID`, finds it with `killall -s`, renices it, ends it with `killall -9` and checks that a second try finds nothing, checks that `script` gives its command a terminal and passes back its status, and that `time -p /bin/sleep 2` reports at least a second.

What changes in use:

- `killall` matches a process by the name in its argument list, the one `ps` shows, as macOS does; the old build matched the program's file name. `killall sshd` no longer finds the processes of SSH sessions, which show as `sshd: root@notty`, and login shells, which show as `-sh`, differ too.
- `killall` prints signal names in lower case and has `-I` and `-q`.
- `time -p` is no longer padded, and `time` ends with the timed command's signal, except after `SIGKILL`, when it ends with 1.
- `renice N` alone ends with 0, and `script` sends `^D` first when its input is not a terminal. `which` is unchanged.

### Upgrade 24: uikittools-ng

`24-uikittools-ng` takes the uikittools row from 1.1.12 to uikittools-ng 2.1.8, another team's successor: 8 files, 425,312 bytes, in `/usr/bin`. `uicache`, `uiopen`, `sbreload`, `sbdidlaunch` and `ldrestart` replace the old ones; `cfversion` and `uiduid` are two copies of its `deviceinfo`, which picks its job by the name it is called by, and `gssc` is its `mgask`. Each is signed with the entitlements upstream gives it, and each links only iOS's own frameworks. No new names are added, and the old `iomfsetgamma` stays, since uikittools-ng has nothing like it.

What iOS 9.3.5 needed:

- `uicache.diff` makes `uicache`, with no option or with `-a` or `-p`, rebuild the whole list of apps with the call uikittools 1.1.12 and Fleet Finch's helper make on iOS 9, in place of uikittools-ng's own registration of one app, which needs Security functions iOS 9.3 does not export and would give every app a container, as iOS 9 does not; and `uicache` ends with 1 only when that rebuild fails, so a failed `-u` still ends with 0, as before, and does not stop a package script that ends with it.
- `uiopen.diff` makes `--path` compare paths and build the program's path from what 9.3.5 has.
- `sbdidlaunch.diff` makes it wait in a run loop, since on 9.3.5 a Darwin notification never reaches `dispatch_main()`, and listen for the two names uikittools 1.1.12 waited for as well.
- `locale.diff` makes `deviceinfo locale` read `NSLocale`'s keys instead of properties from iOS 10.
- `gssc.diff` stops `gssc` telling its user, on standard error, to use `mgask`, which is not installed.
- The recipe's `xpc.h` declares the eight XPC functions `ldrestart` and `sbreload` use, since the SDK has no XPC headers.

Its checks: `uicache --help` and `uiopen --help`, which load their frameworks, and `checks/prints.sh`, which runs `cfversion`, `uiduid` and `gssc ProductType ProductVersion` and prints only a verdict, so that no identifier of the device can appear in a message. It asks `gssc` two questions by name: a bare `gssc` asks about every question uikittools-ng knows, and iOS 9 logs an error for each of the 273 it does not, as the first install on the iPad showed.

What changes in use: a bare `uicache` took 11 to 14 seconds on the iPad, did not restart SpringBoard, and left the list of apps and the Home screen's arrangement as they were. `uicache -p` no longer registers one app but rebuilds the whole list, and `-f` and `-s` are taken and ignored. `gssc` prints 227 answers where the old one printed 98; six of the old ones are now read only by name, and `gssc KEY` prints just that answer. `sbreload` and `ldrestart` were not run, since they restart SpringBoard or the services; the old `sbreload` could not work on this device anyway, since it looks for SpringBoard's launch file where the untether no longer keeps it.

### Upgrade 25: less

`25-less` adds less 710, the pager the device did not have: `/usr/bin/less`, with `/usr/bin/more` as a link to it, as on macOS, and in `/usr/libexec` the helpers less runs to expand file names and to open links, `lessecho` and `less-osc8-open`: 3 files and a link, 303,339 bytes. It draws through `libncursesw.6` of upgrade 6, which reads `/usr/share/terminfo`. Nothing is replaced, no chart row has it, and there is no `lesskey` program, since less 710 reads lesskey files itself. With it `zless`, `zmore`, `xzmore` and `lzless` page.

It is built with `libSystem`'s regular expressions, and `configure` needed no answers.

What iOS 9 needed: `padding-with-xon.diff` makes less skip, on a terminal with XON/XOFF flow control such as vt100, the padding waits the terminal's description asks for, unless they are marked as mandatory, as terminfo prescribes and ncurses' own `tputs` does. iOS 9 lets a wait of 2 to 5 ms last 54 to 98 ms, so after a search on vt100 less answered `q` only 11 to 12 seconds later; with the patch it ends as soon as `q` arrives.

Its checks: `less -V`, and `checks/pipes.sh`, which passes a text with a tab, a UTF-8 `é` and no newline at its end through `less` and `more`, and as a file with `LESS=-S` and `MORE=-s`, and compares what comes out.

What changes in use:

- The device has no locale data, so less uses its ASCII character set whatever `LANG` says: `é` shows as `<C3><A9>`, and a UTF-8 file with more than five such bytes in its first 256 opens with "may be a binary file". `LESSCHARSET=utf-8` shows it right.
- `more` is less in its `more` mode: on a short file it stops at `--More--(END)`, and `MORE=-e` makes it end there.
- `F` can be left only with an interrupt, not with `^X`, since less does not use `poll()` on Darwin before 20, and `v` runs an editor the device does not have.
- A `TERM` the old database lacks, such as `tmux-256color`, runs less as on a dumb terminal.

### Upgrade 26: awk

`26-awk` adds The One True Awk, release 20261106, as `/usr/bin/awk`, where macOS keeps its awk: 1 file, 225,904 bytes, linking only `libSystem`. The device had no awk, nothing else is added, and no chart row has it. Its grammar is made on the build machine by byacc 20260126, which the recipe builds there and does not ship.

What iOS 9 needed:

- `integer-conversions.patch` makes `printf`'s integer conversions and `srand` turn a number into a 64-bit integer first, taking the nearest one for a number beyond that range, 0 for NaN, and the two's complement of a negative number where an unsigned value is wanted; on armv7, `printf "%d"` of 1e19 printed -8446744073709551616.
- `math-errors.patch` makes `log`, `exp` and `^` set the error themselves for results out of range and arguments out of domain, which iOS 9's maths library does not signal, so awk warns of them as it does elsewhere.
- `ieee-arithmetic.patch` clears the flush-to-zero and default-NaN bits that iOS starts armv7 processes with, so numbers below the normal range survive arithmetic and NaN keeps its sign.
- Its main thread has 8 MB of stack, as on macOS, where iOS gives 1008 KB; with iOS's, recursion 3,000 deep crashed.

Its checks: `awk --version`, and `checks/one-liners.sh`, eleven one-liners over fields, `getline`, `printf` with 2^31 and -2^53, `OFMT` and `CONVFMT`, `sub`, `gsub` and `match`, intervals, arrays, commands, `ENVIRON`, `-v`, `srand` and `rand`, and the maths functions, using only `sh`, `mktemp`, `rm` and `cat`.

What changes in use: awk works a byte at a time, as in the C locale, since the device has no locale data: `length` counts bytes, and `toupper` and `tolower` change only ASCII letters. `awk -f /dev/stdin`, and `/dev/stdin` named as a file, fail, since iOS 9 has no `/dev/stdin` or `/dev/fd`; inside a program `"/dev/stdin"` and `"-"` work. `system()`, `getline` from a command and printing to a command run `/bin/sh`. On the iPad upstream's test programs printed what they print on the build machine, apart from the cases that need a UTF-8 locale.

### Licences

| Upgrade             | Licence, as upstream states it                                                                                                                                            | Source                                                                                                                                                                                                                                                                                             |
| ------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| 1 Root certificates | None stated in the tag                                                                                                                                                    | `https://github.com/apple-oss-distributions/security_certificates/archive/refs/tags/security_certificates-55349.120.10.tar.gz`                                                                                                                                                                     |
| 2 Time zone data    | Public domain                                                                                                                                                             | `https://data.iana.org/time-zones/releases/tzdata2026f.tar.gz`, with `tzcode2026f.tar.gz` beside it for `zic`, which runs only on the build machine                                                                                                                                                |
| 3 zlib              | The zlib licence                                                                                                                                                          | `https://github.com/madler/zlib/releases/download/v1.4/zlib-1.4.tar.gz`                                                                                                                                                                                                                            |
| 4 OpenSSL           | Apache License 2.0                                                                                                                                                        | `https://github.com/openssl/openssl/releases/download/openssl-4.1.0/openssl-4.1.0.tar.gz`                                                                                                                                                                                                          |
| 5 OpenSSH           | BSD licences or freer ones, with no GPL code, as its `LICENCE` says                                                                                                       | `https://cdn.openbsd.org/pub/OpenBSD/OpenSSH/portable/openssh-10.6p2.tar.gz`                                                                                                                                                                                                                       |
| 6 ncurses           | An MIT-style licence                                                                                                                                                      | `https://ftp.gnu.org/gnu/ncurses/ncurses-6.6.tar.gz`                                                                                                                                                                                                                                               |
| 7 readline          | GPL 3 or later                                                                                                                                                            | `https://ftp.gnu.org/gnu/readline/readline-8.3.tar.gz`, with `readline83-001` to `readline83-006` from `https://ftp.gnu.org/gnu/readline/readline-8.3-patches/`                                                                                                                                    |
| 8 bash              | GPL 3 or later                                                                                                                                                            | `https://ftp.gnu.org/gnu/bash/bash-5.3.tar.gz`, with `bash53-001` to `bash53-020` from `https://ftp.gnu.org/gnu/bash/bash-5.3-patches/`                                                                                                                                                            |
| 9 bzip2             | A BSD-style licence                                                                                                                                                       | `https://sourceware.org/pub/bzip2/bzip2-1.0.8.tar.gz`                                                                                                                                                                                                                                              |
| 10 XZ Utils         | 0BSD for liblzma and the programs; GPL 2 or later for `xzdiff`, `xzgrep` and `xzmore`                                                                                     | `https://github.com/tukaani-project/xz/releases/download/v5.8.4/xz-5.8.4.tar.gz`                                                                                                                                                                                                                   |
| 11 gzip             | GPL 3 or later                                                                                                                                                            | `https://ftp.gnu.org/gnu/gzip/gzip-1.15.tar.gz`                                                                                                                                                                                                                                                    |
| 12 tar              | GPL 3 or later                                                                                                                                                            | `https://ftp.gnu.org/gnu/tar/tar-1.35.tar.gz`                                                                                                                                                                                                                                                      |
| 13 coreutils        | GPL 3 or later                                                                                                                                                            | `https://ftp.gnu.org/gnu/coreutils/coreutils-9.12.tar.xz`                                                                                                                                                                                                                                          |
| 14 sed              | GPL 3 or later                                                                                                                                                            | `https://ftp.gnu.org/gnu/sed/sed-4.10.tar.gz`                                                                                                                                                                                                                                                      |
| 15 grep             | GPL 3 or later                                                                                                                                                            | `https://ftp.gnu.org/gnu/grep/grep-3.12.tar.xz`                                                                                                                                                                                                                                                    |
| 16 findutils        | GPL 3 or later                                                                                                                                                            | `https://ftp.gnu.org/gnu/findutils/findutils-4.11.0.tar.xz`                                                                                                                                                                                                                                        |
| 17 diffutils        | GPL 3 or later                                                                                                                                                            | `https://ftp.gnu.org/gnu/diffutils/diffutils-3.12.tar.xz`                                                                                                                                                                                                                                          |
| 18 debianutils      | GPL 2 or later                                                                                                                                                            | `https://deb.debian.org/debian/pool/main/d/debianutils/debianutils_5.24.tar.xz`                                                                                                                                                                                                                    |
| 19 dpkg             | GPL 2 or later; libmd's MD5 code, the part dpkg uses, is in the public domain                                                                                             | `https://deb.debian.org/debian/pool/main/d/dpkg/dpkg_1.23.12.tar.xz` and `https://archive.hadrons.org/software/libmd/libmd-1.3.0.tar.xz`                                                                                                                                                           |
| 20 OpenPAM          | BSD 3-clause                                                                                                                                                              | `https://github.com/apple-oss-distributions/OpenPAM/archive/refs/tags/OpenPAM-35.tar.gz`                                                                                                                                                                                                           |
| 21 pam-modules      | Apple Public Source License 2.0 for `pam_launchd`; BSD-style licences for the rest, of which `pam_wheel` and `pam_securetty` may also be taken under the GPL              | `https://github.com/apple-oss-distributions/pam_modules/archive/refs/tags/pam_modules-217.100.6.tar.gz`, `https://github.com/apple-oss-distributions/pam_modules/archive/refs/tags/pam_modules-36.1.tar.gz` and `https://github.com/apple-oss-distributions/pam/archive/refs/tags/pam-32.1.tar.gz` |
| 22 system-cmds      | File by file: BSD licences, the Apple Public Source License 1.0, 1.1 or 2.0 for Apple's own code, MIT's notice for `getconf`, and the public domain for `zic` and `zdump` | `https://github.com/apple-oss-distributions/system_cmds/archive/refs/tags/system_cmds-1042.120.1.tar.gz`                                                                                                                                                                                           |
| 23 shell-cmds       | BSD 2-clause for `killall`, BSD 3-clause for the others                                                                                                                   | `https://github.com/apple-oss-distributions/shell_cmds/archive/refs/tags/shell_cmds-329.tar.gz`                                                                                                                                                                                                    |
| 24 uikittools-ng    | BSD 3-clause and BSD 4-clause, file by file, and a notice of free use from their author for `ldrestart` and the launchd part of `sbreload`                                | `https://github.com/ProcursusTeam/uikittools-ng/archive/refs/tags/v2.1.8.tar.gz`                                                                                                                                                                                                                   |
| 25 less             | GPL 3 or later, or the Less License, at the choice of whoever takes it                                                                                                    | `https://www.greenwoodsoftware.com/less/less-710.tar.gz`                                                                                                                                                                                                                                           |
| 26 awk              | Lucent Technologies' permission notice, a permissive licence                                                                                                              | `https://github.com/onetrueawk/awk/archive/refs/tags/20261106.tar.gz`, and `https://invisible-island.net/archives/byacc/byacc-20260126.tgz`, which only makes the grammar on the build machine                                                                                                     |

Conveying the programs under the GPL, readline, bash, the XZ scripts, gzip, tar, coreutils, sed, grep, findutils, diffutils, `run-parts`, dpkg, and less where it is taken under the GPL, needs their source offered with them; the recipes pin the exact upstream archives by SHA-256, and those archives with the recipes' patches are that source.

### What the upgrades leave for later

- ICU keeps time zone data 2016e, so Foundation and the apps do too. On iOS 9 the only way to change that is to replace ICU's whole data file, `icudt55l.dat`, 26.6 MB, with the device's own file with 2026f's four time zone resources put in, which this ICU was shown to load. No recipe can make it from a download, and `tzinit` points `/var/db/icu` at the stock folder at every start.
- tz is used in its main form, without `backzone`. The rearguard form would keep the C library's daylight saving flags in line with ICU's at no cost in offsets, and `backzone` would keep the separate histories of the zones that became links.
- Old libraries stay, although no program left on the device is known to link them once all 26 are in: readline 6.0, the old package's ncurses 5.7 in `/usr/lib`, OpenSSL 0.9.8 with its engines and `/usr/lib/ssl`, `liblzmadec`, and libpam.1 with its nine modules. So do `/usr/libexec/code` and `bigram` and the ten dangling aliases in `/usr/share/terminfo`. A later cleanup could remove them.
- The terminal descriptions are the old set, without `tmux-256color`, `xterm-direct` and others. Once nothing reads them through ncurses 5.7, which is after upgrades 7, 8 and 19, they could be compiled again with `tic` 6.6.
- uikittools-ng's `sbreload`, `ldrestart` and `uicache -r` were never run, since they restart SpringBoard or services, and launchd's stop request (routine 814) is not proven on 9.3.5.
- The device has no locale data at all, so awk, sed, grep, coreutils and less work in the C locale. less shows UTF-8 only with `LESSCHARSET=utf-8`, which an `/etc/syslesskey` with an `#env` section, or the shell profile, could set.
- There is no zstd: dpkg cannot read packages compressed with it, as 1.18.10 could not.
- `time_t` is 32 bits on armv7 iOS, so tar, coreutils and the rest cannot handle dates after 2038-01-19 03:14:07 UTC, as before.
- The PAM policies other than `login` keep the Linux-PAM form. With libpam.2, `sshd` has no account or session lines and `passwd` and `chkpasswd` no password lines, so OpenPAM would take those from `other`, which refuses, and `su` refuses mobile through `pam_wheel`. Nothing uses them with libpam.2 today: OpenSSH is built without PAM, and `passwd` works on the files.
- No check covers a root password login over SSH, which the desktop app's enrolment uses; one should be tried after installing, as it was on the test iPad. A put-back that restored `sshd` but not `sshd_config` would leave port 22 without a working `sshd`, since 6.7 cannot run with the new settings and the helper goes on past a path it cannot restore.
- diffutils lacks upstream's fixes made after 3.12 for integer overflows in `diff` and `diff3`, which matter only for huge or crafted input; they come with the next release.
- The two test packages in dpkg's check are compressed by the build machine's Python. A Python built on another zlib, such as zlib-ng, could make other bytes and make `--check` report them.
- Choices open to change: `killall`'s matching by the name in the argument list and its lower-case signal names, `time` counting time asleep, `ls` quoting names on a terminal and grep's status 2 for a folder, all as upstream has them, and tar's remote shell being `ssh` where upstream's is `rsh`.

### An update system, later

The upgrades are a snapshot. They bring a device to the versions the charts name on the day the app was built, and a newer upgrade reaches a device only inside a newer build of Fleet Finch. Still to be built is an update system that delivers new and changed upgrades to devices by itself. It will need a place the device fetches the index and the upgrade folders from, a signature on them that the helper checks before it installs anything, the same folder format, so that what is downloaded is installed by the code that installs what is bundled, and versions in the index, so that a device asks only for what is newer than `patches.plist` records. The look-ups behind the Current version column, done by hand today, belong to it as well.

### What it was tested on

Tested on the iPad 2 on iOS 9.3.5 with Cydia removed.

- Both charts were captured at 768 and 1,024 points across, and with an iPhone-only build at 320 and 480, and turned from one to the other while open. In every case each cell had room for its text. Under 500 points the text is a size smaller and the columns have widths of their own, set so that the ten-digit certificate versions stay on one line. On a screen less than 375 points across, the button's title is set smaller so that the page's title fits beside it.
- Opening the page holds the main thread for 24 ms before it moves, 40 ms the first time, when the text of both charts is measured. iOS then takes about 0.19 seconds to draw the first screen of 16 packages. Text heights and row heights are kept after the first measuring; before that the page took half a second with one chart.
- The line shown before the first reading was seen at the start of the app and gave way to the chart.
- `FFVersionIsNewer` gave the same answer as `dpkg --compare-versions` on the device for 87 pairs of versions: every installed and current version in the list both ways round, and cases with epochs, revisions, `~` and letters.
- The reader of dpkg's records was run on the device against the 114 set-aside entries, which is what a device with Cydia still installed has, and found the same 24 versions that Fleet Finch recorded.
- Next to a build of the commit before it, the package differs in the app's program and the new list and in nothing else: the root helper and both launch services are the same files.

- On 2026-11-30, with all 26 upgrades installed, the page showed 21 rows under Dependencies and 2 under Rest of the System, each at its current version, Utilities' Patches line read 26 of 26 installed, and Install all upgrades said that every upgrade is installed.
- A build whose list named another build of iOS showed Not checked for each of the 14 recorded versions and highlighted none of them. The versions read from the device, iOS, Safari, the certificates, the time zone data and the three packages, were unchanged.

The first upgrade and the installer, on 2026-11-29:

- A throwaway program asked iOS about each of 279 certificates by itself: the 189 of the old store, the 158 of the new one and the 32 in the user's trust settings. Before the upgrade the 189 and the 32 were trusted, and 71 of the 90 new roots were not. After it all 158 were trusted, and of the 121 that went, 115 were not; two still were through the user's settings and four through a newer issue of the same root in the list.
- A second one opened secure connections from the iPad to 30 hosts. With the upgrade 26 real sites verified and four with deliberately broken certificates were refused. Without it three of the 26, `www.ssl.com`, `www.harica.gr` and `www.buypass.com`, were refused too.
- `fleetfinch patches install` and Install all upgrades in the app each installed it in about twelve seconds, five of them spent waiting for `securityd`, which had to be ended with `SIGKILL`. The button asked first, said what was installed, and pressed again said there was nothing to install.
- `fleetfinch patches undo` put the six replaced files back byte for byte, with their modes and owners, removed `cert.pem` and its own copies, and the first program then printed exactly what it had printed before the upgrade.
- After a restart `securityd` reported 2026040100, both programs gave the same answers as before it, and the helper's check passed and took the upgrade off trial.
- The package's `Patches` folder was compared with the source after a build: the same files.
- The recipe, run from a fresh download, made again byte for byte the eight files that are checked in, which are the ones the iPad had when the upgrade was tested. With one of them changed and one deleted, `--check` named both and failed, and a build put them back.
- What Finch Logs recorded during each step is in `patch-log.txt` here, which git ignores. Its warnings were ones the same start shows without the upgrade, lines `securityd` writes when it is asked about an untrusted certificate, and three lines about an extension in a revocation answer.

Not tested: an upgrade that fails part of the way, the put-back after a restart that leaves the device unreachable, a device where Cydia is still installed, a real touch on the button, another jailbreak, where the packages may differ and a row would read Not installed, and another model or build of iOS, where which app needs what has not been worked out.

All 26 upgrades, on 2026-11-30:

- Before them the installer was tried on zlib and on throwaway upgrades under `/private/var/tmp`: a setuid file, a file owned by another user, a file replaced by a link, paths taken away, deep folders, all four kinds of check, a failed check, which put the upgrade back, a check that ran past its time and was ended, a put-back refused while another upgrade needed it, and a put-back that restored everything. A settings file changed on the device made the helper refuse the whole upgrade and change nothing, and checks ran at niceness 0 under a helper at -20.
- Each upgrade was installed on the iPad with `fleetfinch patches install NAME`, one at a time in the order of `Patches.plist`, from time zone data at 05:52 to awk at 06:21; root certificates had been installed the day before. Every check passed at install.
- The iPad was restarted three times: after OpenSSH, with time zone data, zlib, OpenSSL and OpenSSH on trial; after bash, with ncurses, readline and bash; and after awk, with the 18 upgrades from bzip2 on, by the new `sync` and `reboot`. Each time SSH answered about 48 seconds after the command and the system volume could be written, and the helper ran the 8, 13 and 68 checks of the upgrades on trial, which all passed, and took them off trial.
- Afterwards `fleetfinch patches check` found all 849 files and 22 links in place and all 90 checks passing, and `fleetfinch cydia check` passed.
- Logins from this computer to the new `sshd` negotiated `mlkem768x25519-sha256`, with the old RSA host key signed as `rsa-sha2-512`. A command, an interactive login shell, a copy through `cat >` as the desktop app copies, and `scp` in both its SFTP mode and its old protocol worked. A connection opened beforehand through the old `sshd` was kept as a way back, and was not needed.
- A root password login over SSH, the method the desktop app's enrolment uses, worked when tried by hand at 09:21, after the last restart.
- A shell started before the bash upgrade kept answering through it, and new sessions, `sh -c` and an interactive login ran bash 5.3.20.
- dpkg 1.23.12 installed Fleet Finch's own package over itself twice with the desktop app's commands, a dry run, `--force-confdef --force-confold -i` and `uicache`. Its scripts ran, its launch services were loaded again, and `dpkg --audit` reported nothing. `com.fleetfinch.base` then provided `bash (= 5.3.20)`, `coreutils-bin (= 9.12)`, `dpkg (= 1.23.12)`, `openssh (= 10.6p2)` and the rest.
- The commands the desktop app runs on a device printed what they printed before the upgrades, apart from three things: the app's installed size, which now counts the upgrades it carries, the versions `com.fleetfinch.base` provides, and one progress line in which dpkg 1.23 shortens the path of the package, a line the app does not read.
- File times survived `touch -d`, `cp -p`, `gzip -d`, `tar -x` and `mv`, and `touch -h` changed only a link's own time, on a system without the calls gnulib prefers for them. `find -P` and `-L`, `grep -r` and `-R`, and `diff -r` met a loop of symbolic links as they do on Linux, and `sort -z`, `xargs -0`, `sed -i`, `stat -f`, `du`, `df`, `id` and `date -d` in a named zone gave the expected answers.
- The first install of time zone data made iOS report the helper for passing its 48 MB memory limit. The helper writes its record after each file it places, and every copy of the record stayed in memory until the install ended. Each file's step now frees what it used: time zone data put back and installed again peaked at 6 MB, with no report.
- No crash report was written from the first install to the last restart.

Not tested with the upgrades: `sbreload`, `ldrestart`, `halt` and `vifs`; an after-restart check that fails, since none did; and Install all upgrades in the app with all 26, which were installed from the command line.
