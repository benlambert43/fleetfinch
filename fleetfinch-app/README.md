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

The app opens on a tab bar with four screens. Stock Apps and Services, Cydia and the chart behind Apply patches under Utilities are real; every other feature is a placeholder for now: its row opens a page that says what it will do and that it is coming soon.

| Tab       | Source                        | What it will hold                                                                                                                                                                                                                                                                                                                                                                                                         |
| --------- | ----------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Home      | `app/FFHomeController.m`      | The device's name, model and iOS version, which are real                                                                                                                                                                                                                                                                                                                                                                  |
| Utilities | `app/FFUtilitiesController.m` | A summary of what has been removed and patched, of which the stock apps and services line and the Cydia line are real, then the stock apps and services cleanup and the Cydia removal, which are real too. Last comes Patches with one row, Apply patches, which opens the chart of the packages the kept parts depend on. Its button installs the upgrades that come with the app; the first, for certificates, is built |
| Apps      | `app/FFAppsController.m`      | The app store's apps, tools and extensions, and what has been installed from it                                                                                                                                                                                                                                                                                                                                           |
| Settings  | `app/FFSettingsController.m`  | The settings the stock Settings app does not have, and the app's version and build, which are real                                                                                                                                                                                                                                                                                                                        |

Every screen is a grouped list built by `app/FFListController.m`: a screen returns its sections from `buildSections`, each with a header, rows and a footer. A row with an `about` text opens `app/FFPlaceholderController.m`, a row with an `action` runs it when tapped, and a button row is drawn in the tint color, or in red when it removes something. Rows are one line each, title on the left and value on the right, so they keep their height at iPhone width on iOS 9. A long section can hand out its rows one at a time through `rowAt`, so a group of 2,198 things builds only the rows on screen. A section with `widths` is a chart: each of its rows gives `columns`, which `app/FFChartCell.m` draws side by side with text that wraps, and `narrowWidths` takes the place of `widths` where the chart has less than 500 points across. `app/FFTheme.m` holds the tint color and draws the tab icons.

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

## Cleanup

Stock Apps and Services (`app/FFCleanupController.m`) removes what `app/Resources/Cleanup.plist` lists and can put all of it back. The list is made of groups, and a run goes through them in the order they are written: the stock apps first, then files on the system volume that nothing needs any more, then launch services. A group may carry a `models` list, and is then left out on any other model: the cellular radio software, for one, is only unused on an iPad without a cellular radio. Removing the apps first takes away most of what asks the background services for work, so the services can be judged with their clients gone.

The page shows what is removed and what is still installed with the space each takes, the free space on the system volume, each group, a red Remove Stock Apps and Services button, and Put Everything Back once something has been removed. A tap on a group lists what is in it (`app/FFCleanupGroupController.m`) with buttons to remove or put back that group alone. Every button asks first.

### How a removal is made

The app runs as `mobile` and cannot change the system volume. It writes a request file into `/private/var/mobile/Library/FleetFinch/Requests`, and launchd, which watches that folder, starts `fleetfinch serve` as root. The helper posts `com.fleetfinch.app.cleanup.changed` as it goes and the app follows it through `/private/var/FleetFinch/progress.plist`, which the pages and the progress strip both show.

For each thing on the list the helper:

1. Makes sure the system volume can be written. A jailbroken start now and then leaves it read-only (about one in twenty on the test device); the helper remounts it with `/sbin/mount -u -w /`, and stops with a message if that does not work.
2. Refuses it unless it is on the list, sits in one of the system volume's folders, and is not something the device needs to start, to be reached, or to keep Safari, Settings, SpringBoard and Fleet Finch (`FFKeptTrees` and `FFKeptFiles` in `tool/FFCleaner.m`).
3. Copies it to `/private/var/FleetFinch/Removed`, under the same path it had, and compares the copy with the original. The copy keeps the file system's compression, so it goes back at the size it had.
4. Writes its path to the batch's list in `/private/var/FleetFinch/Batches`, then deletes the original.

`/private/var/FleetFinch/cleanup.plist` records each run as a batch, and the batch is written there before its first change, so a run that is cut short is still known. `/private/var/FleetFinch/cleanup.log` keeps a line for everything done.

### Launch services

A launch service is the one kind of thing whose removal can make the device unreachable while it is still running, so it gets its own treatment. A definition that launchd does not load on this hardware (its `LimitLoadToHardware` or `LimitLoadFromHardware` rules the device out) is removed as a plain file, because several definitions can share one label and unloading by the unused file would stop the one that is running. The helper waits until the processors are calm, unloads the one service with `launchctl unload`, and watches the processors for nine seconds. If they stay full, it loads the service again and leaves it where it is. That is what happens when other parts of iOS depend on the service: on iOS 9.3.5, unloading `com.apple.identityservicesd` makes eight other processes, SpringBoard and the Wi-Fi service among them, ask for it about fifty times a second each, which fills both processors and leaves no time for anything launchd starts at background priority, the SSH service included.

The helper's launch service runs at the highest priority launchd gives (`Nice` -20, `ProcessType` `Interactive`) and the helper fixes its own priority above ordinary services, so it can still load a service back, or put a batch back, on a device in that state.

### After a restart

A batch that has not been through a restart is on trial. The helper runs at every start, and if such a batch exists it waits two minutes and then checks, up to seven times twenty seconds apart, that the Home screen is running and has stayed up, the device has a network address, the SSH port answers if it did before, and the processors are not still full. The Home screen counts as having stayed up once it is two and a half minutes old and iOS's watchdog has written no `stacks+backboardd` report since the start: without a service it waits for, iOS kills and restarts the Home screen every two minutes, and restarts the device after the second time. If that holds, the batch is marked as through a restart. If it does not, the helper puts the batch back, and restarts the device once if it still cannot be reached.

### Putting things back

Put Everything Back, or Put This Group Back on a group's page, copies each thing from `/private/var/FleetFinch/Removed` to where it was, compares the copy with the kept one byte for byte, and only then deletes the kept one. The last batch goes back first and each batch backwards, so a program is back before the launch definition that runs it. A definition that loads on this hardware is loaded with `launchctl load` as soon as it is back, and the Home screen's list of apps is made again once apps have returned. Restart the device afterwards, so that every service starts the way it does on the stock system.

The Home screen's arrangement goes back too. iOS forgets where an app's icon was when the app goes, so before a run takes apps away the helper asks SpringBoard for its arrangement and keeps it in `/private/var/FleetFinch/arrangement.plist`. It does that only while every listed app is still installed, so a later run cannot replace it with a half-empty Home screen. When a put-back has returned apps and none of the listed apps is still removed, the helper hands the arrangement back to SpringBoard and reads it again until every returned app is shown in its place, then deletes its copy (`tool/FFArrangement.m`). It uses the calls Apple's own icon service uses for iTunes, `SBGetIconState` and `SBSetIconState`, which SpringBoard allows to a program with the `com.apple.springboard.iconState` entitlement. The apps come back with the blue dot iOS gives a new app. A device that was cleaned up by a build without this has nothing saved, and its apps return where iOS puts them.

While the helper works, in either direction, the SSH service can answer late or not at all for a minute or two at a time. The helper runs above everything else, and this jailbreak's SSH service is started by launchd at background priority, so it waits. It answers again by itself.

### Reachable while asleep

An iPad on battery goes to sleep a few seconds after its screen turns off, and iOS switches the Wi-Fi chip off for the sleep unless some program has asked the Wi-Fi service to keep it joined. On the stock system the push service, `apsd`, asks for that, but only while other services are registered with it. Once the list is removed nothing asks, and the device drops off the network every time it sleeps: the test iPad could not be reached for 53 minutes, until a timer of iOS's own woke it. No single service is the cause, so trying services one at a time does not find it, and putting `apsd` back alone changes nothing, because with nothing registered it stops by itself after seventeen seconds.

So Fleet Finch asks for it itself. The launch service `com.fleetfinch.app.reach` runs `fleetfinch keep-reachable` (`tool/FFStayJoined.m`) from every start. It makes the request `apsd` made, `WiFiManagerClientSetWoWState`, and stays running to hold it: the Wi-Fi service keeps one request for each program, and Wi-Fi stays joined while any of them wants it. It takes about 1.5 MB of memory and no processor time. With it a sleeping device stays joined, a packet addressed to it wakes it, it answers, and it goes back to sleep about five seconds later, as on the stock system. `fleetfinch cleanup check` says which way the setting is.

On battery a connection can still fail now and then, as it can on the stock system: iOS goes back to sleep five seconds after a wake whatever is in progress, so a connection that arrives in the instant the device falls asleep gets no answer until the caller gives up. The next try is answered. A device on its charger does not sleep.

### From a shell

| Command                                          | What it does                                                                                     |
| ------------------------------------------------ | ------------------------------------------------------------------------------------------------ |
| `fleetfinch cleanup status`                      | Each group with how much of it is installed, removed or not on this device, and each batch       |
| `fleetfinch cleanup list [GROUP]`                | Each thing on the list with its state and size                                                   |
| `fleetfinch cleanup check`                       | Whether the device can be reached, awake and asleep, and any launch service without its program  |
| `fleetfinch cleanup remove [GROUP \| PATH ...]`  | Removes the groups or listed paths named, or everything listed; the work is handed to the helper |
| `fleetfinch cleanup restore [GROUP \| PATH ...]` | Puts them back, or everything that was removed                                                   |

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

The page shows whether Cydia is installed, the parts that stay, the groups that go, a red Remove Cydia button, and Put Cydia Back once it has been removed. A tap on a part that stays lists what is in it (`app/FFKeptController.m`). Cydia is removed and put back as a whole, so a group's page has no buttons of its own. `app/Resources/Cydia.plist` holds both lists.

### What Cydia's set-up put on the device

On the test iPad, set up with Carbon, the iocaste untether and OpenSSH, 1,121 files, folders and links had been added to the system volume since iOS was restored, and dpkg listed 118 packages: 34 real ones, 82 placeholders that Cydia writes to describe the device, and the two Finch apps. Every one of those 1,121 entries is either kept, removed, part of a Finch app, or named below as left alone.

### What stays

| Part               | Came as                                                                                                                                                                                             | Things | What it is                                                                                                                |
| ------------------ | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ------ | ------------------------------------------------------------------------------------------------------------------------- |
| iocaste untether   | `com.staturnz.iocaste` 1.0                                                                                                                                                                          | 16     | What starts the jailbreak again at every restart                                                                          |
| OpenSSH            | `openssh` 6.7p1, `openssl` 0.9.8zg                                                                                                                                                                  | 25     | The SSH service with its launch service, settings and host keys, the SSH tools, and the OpenSSL library they are built on |
| Shell and Commands | `bash`, `readline`, `ncurses`, `coreutils-bin`, `grep`, `sed`, `findutils`, `diffutils`, `system-cmds`, `shell-cmds`, `darwintools`, `debianutils`, `profile.d`, `pam`, `pam-modules`, `uikittools` | 144    | The shell an SSH session starts, the commands Fleet Finch and its installers run in it, and the libraries they load       |
| Package Tool       | `dpkg`, `tar`, `gzip`, `bzip2`, `lzma`                                                                                                                                                              | 49     | dpkg, which installs Fleet Finch and Finch Logs, the archive tools it runs, and its record of what is installed           |

The untether's package owns two files, `/usr/bin/iocaste` and `/usr/lib/iocaste.dylib`. The rest of what a restart needs was written by `iocaste install` and belongs to no package, so the list names it file by file. Read from the installer and from the files it wrote, a start goes like this:

1. launchd starts `/usr/libexec/wifiFirmwareLoader`, which the untether turned into a link to Apple's own `/usr/libexec/dhcpd`.
2. `dhcpd` reads `/etc/dhcpd.conf`, which makes it run `/usr/sbin/racoon` 129 times, each time with one file from `/var/root/iocaste/stage1`. Many of those runs crash, which is how it works.
3. `racoon` is led to `/etc/racoon/stage2`, a link to `/var/root/iocaste/stage2.bin`, and on through `stage3.bin` to load `/usr/lib/iocaste.dylib`, for which it borrows the code signature of `/usr/lib/system/introspection/libdispatch.dylib`.
4. That library applies `/var/root/iocaste/patches.bin` to the kernel, makes the system volume writable, runs the firmware loader that was moved to `wifiFirmwareLoader_orig`, and loads everything in `/Library/LaunchDaemons` with `/bin/launchctl`. SpringBoard's definition was moved into that folder, so the Home screen starts once this is done.

Nothing in that chain runs a shell or anything of Cydia. The package's removal script runs `iocaste uninstall`, so removing the package through dpkg would have taken the jailbreak away at the next restart. That is the main reason dpkg no longer lists it.

The SSH service needs less than its package suggests: `sshd` loads only `libcrypto.0.9.8.dylib`, and each connection starts `/bin/sh`, which is `bash` with its `readline`, `history` and `ncurses` libraries. The packages are kept whole all the same. The Shell and Commands part is what the desktop app's sessions, Fleet Finch's own install scripts and dpkg run.

### Taking the parts over

When Remove Cydia is pressed, the helper does this before it removes anything:

1. It looks for every one of the 234 kept paths. If one is missing it removes nothing and says which, because the list was then made for a different set-up.
2. It writes its own record, `/private/var/FleetFinch/lifted.plist`: the packages each part came as with their versions, and each of the 685 files, folders and links in the parts with its type, permissions, owner, size and SHA-256. The folders that change in use, such as the host keys in `/etc/ssh` and dpkg's database, are recorded by their presence only. `fleetfinch cydia check` compares the device with this record.

Then it removes Cydia, and once nothing of Cydia is left it sets dpkg's records of Cydia's packages aside: their entries in `status` and `available` and their files in `info` move to `/private/var/FleetFinch/Records`. That covers the packages that are removed, the packages whose files stay, and Cydia's placeholders. In their place it writes one entry of its own, `com.fleetfinch.base`. That entry is marked essential, owns no files and has no scripts, so dpkg refuses to remove it and would remove nothing if forced. Its `Provides` field names each kept package at the version it had, and `firmware` at the version of iOS, so a package that depends on `bash`, `dpkg (>= 1.14.25-8)` or `firmware (>= 9.0)` still installs. Fleet Finch and Finch Logs depend on `firmware`, which was one of Cydia's placeholders. If dpkg cannot read its records afterwards, the helper puts them back at once.

From then on the helper refuses to remove anything that lies inside a kept path or contains one, whichever list asks.

### What goes

| Group                        | Things | What it is                                                                                                                                                                                                          |
| ---------------------------- | ------ | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Cydia                        | 1      | The app and its translations                                                                                                                                                                                        |
| Start-Up Service and Helpers | 2      | `com.saurik.Cydia.Startup`, which ran a script at every start to write Cydia's placeholders into dpkg's records again and to install any package left in a folder for it, and the helpers Cydia used to act as root |
| APT and GnuPG                | 17     | The library Cydia used to find and download packages, its sources and their keys, the tool that checked their signatures, and the icons of the BigBoss source                                                       |
| Installer Patch              | 3      | A library for the app installer of iOS that nothing on the device loads, and `ldid`, which only it needed                                                                                                           |
| Development Files            | 7      | The header files and link libraries of the packages. The device has no compiler                                                                                                                                     |
| Settings and Records         | 6      | What Cydia kept about its sources and packages, its settings, `/.cydia_no_stash`, and the `/User` link its script made at every start                                                                               |
| Caches and Logs              | 6      | The package lists Cydia downloaded, its page cache and its logs                                                                                                                                                     |

The first six groups are copied to `/private/var/FleetFinch/Removed` like everything the stock cleanup removes. The caches and logs are deleted without a copy, because Cydia downloads them again when it is opened; they are 68 MB of the 82 MB that goes.

Left alone, because they are not Cydia's: the certificate tool and the marker of the Carbon jailbreak (`/usr/local/bin/CertificateManager`, `/.installed_carbon`), the app installer and app list service of iOS as the jailbreak signed them (`/usr/libexec/installd`, `/usr/libexec/lsd`), and `/var/db/stash`, where the set-up moved the modules that `passwd` and `login` load.

### After a restart, and putting Cydia back

The removal is one batch like any other. Until it has been through a restart, the helper checks at the next start that the Home screen stays up, the device has a network address and the SSH port answers, and puts Cydia back by itself if not.

Put Cydia Back returns dpkg's records first and Cydia's files second. The order matters: loading Cydia's start-up service runs its script at once, and the script reads dpkg's `status`, spends ten seconds or more asking the device about itself, and writes the file back from what it read. If the files went first, it would read the short file and write it over the full one. The script writes the placeholders again as the device is at that moment, so their number can differ by one or two from before. Cydia's icon comes back where iOS puts a new app.

### From a shell

| Command                         | What it does                                                                                              |
| ------------------------------- | --------------------------------------------------------------------------------------------------------- |
| `fleetfinch cydia status`       | The parts that stay with their packages, each group that goes, the batches, and where dpkg's records are  |
| `fleetfinch cydia list [GROUP]` | Each thing that goes with Cydia, with its state and size                                                  |
| `fleetfinch cydia check`        | Whether every kept path is there, what has changed since it was recorded, and what a removal would refuse |
| `fleetfinch cydia remove`       | Takes the parts over, then removes Cydia                                                                  |
| `fleetfinch cydia restore`      | Puts Cydia back                                                                                           |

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

Apply patches under Utilities (`app/FFPatchesController.m`) opens a chart of the packages that the four kept parts depend on: the iocaste untether, OpenSSH, the shell with its commands, and the package tool. It is the stock of what a patch will have to upgrade. A second chart under it, Rest of the System, lists the same four things for what else the system volume holds. The button at the top right, Install all upgrades, installs the upgrades that came with the app, one at a time, and a section above the charts lists them with their state: see Bundled upgrades below.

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
- `bash` asks for `/usr/lib/libncurses.5.dylib`, and iOS answers with its own ncurses from the shared library cache, a library called `libncurses.5.4.dylib` that reports version 5.7. The file of that name from the `ncurses` package is never loaded. `libreadline` and `libhistory` do load from the package's files.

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

The second chart is the `system` entry of the same file: the `model` and `build` its recorded versions were read on, `apps`, the nine names that Everything stands for, and `items`. An item has `id`, `current` and `users`, and says where its version comes from: `plist` and `key` for a value in a property list on the device, `file` for the first line of a file, `recorded` for a version that holds for that build of iOS, or none of these for a package that dpkg lists. The current versions of the three Finch packages are written there by hand and have to follow their `control` files.

### Bundled upgrades

The upgrades come with the app. They are in `app/Resources/Patches`, which the package installs as `/Applications/FleetFinch.app/Patches`:

| Path                  | What it is                                                                                                              |
| --------------------- | ----------------------------------------------------------------------------------------------------------------------- |
| `Patches.plist`       | The folders of the upgrades, in the order they are installed                                                            |
| `NN-name/patch.plist` | One upgrade: `id`, `title`, `version`, `about`, `source`, its `files`, the programs to end afterwards, and its `checks` |
| `NN-name/files/`      | The new files, laid out by the path each one is installed at                                                            |

Each entry of `files` has the `path` on the device and the file's `mode`, `size` and `sha256`. `restarts` names programs that are ended once the files are in place, so that they start again and read them. The folder holds one upgrade so far.

Install all upgrades asks first and then writes a request for the helper, as the cleanup does. `shared/FFPatches.m` reads the folder for the app and the helper, and `tool/FFPatcher.m` does the work. The helper takes the upgrades that are not installed yet strictly one at a time, in the order of `Patches.plist`, and stops at the first that fails. For one upgrade it:

1. Checks that every file that came with the app has the checksum the upgrade lists, that the system volume can be written and that it has room.
2. Writes the upgrade into `/private/var/FleetFinch/patches.plist` before its first change, with what the device could be reached by at that moment.
3. Takes the files in the order they are listed. It copies the file it is about to replace to `/private/var/FleetFinch/Patched/<id>/<version>`, under the path it had, and compares the copy. Then it writes the new file beside the old one, checks its checksum and renames it into place, so that a program which has the old file open keeps it.
4. Ends the programs named in `restarts` and runs the `checks`. There is one kind of check so far, `trust-store`, which asks iOS what version of its trusted certificates it has loaded.
5. Marks the upgrade as installed. If any step failed, it puts back what the upgrade had changed and says why.

An installed upgrade is on trial until the device has been restarted. At the next start the helper checks what it checks after a removal (After a restart, above), and puts the upgrade back by itself if the device cannot be reached. An upgrade that a restart cut short is put back when the helper next starts.

The page lists the upgrades above the charts as Not installed, as Installed, on trial until a restart, or as Installed. It has no button that puts an upgrade back; the helper's command does that.

| Command                                 | What it does                                                                          |
| --------------------------------------- | ------------------------------------------------------------------------------------- |
| `fleetfinch patches status`             | The upgrades that came with the app, in order, and which of them are installed        |
| `fleetfinch patches check`              | Whether the files of the installed upgrades are still the ones they put there         |
| `fleetfinch patches install [NAME ...]` | Installs those not installed yet, or the ones named; the work is handed to the helper |
| `fleetfinch patches undo [NAME ...]`    | Puts back what they replaced, the last one first, or what the ones named replaced     |

### Recipes

What makes an upgrade's files is in `recipes`, one folder for each upgrade under the name it has in `app/Resources/Patches`:

| Path                        | What it is                                                                                               |
| --------------------------- | -------------------------------------------------------------------------------------------------------- |
| `recipes/build.py`          | Runs the recipes and compares what they make with what is checked in                                     |
| `recipes/tools.py`          | What every recipe uses: fetching a source and checking it, unpacking it, listing files for a manifest    |
| `recipes/NN-name/recipe.py` | One upgrade: where its source comes from, the checksum that source must have, and how its files are made |

| Command                                         | What it does                                                                    |
| ----------------------------------------------- | ------------------------------------------------------------------------------- |
| `npm run build:patches`                         | Makes every upgrade's `files` and `patch.plist` again and replaces what differs |
| `npm run build:patches -- --check`              | Writes nothing: names the files that differ, and fails if there are any         |
| `npm run build:patches -- 01-root-certificates` | The same for the recipes named, with or without `--check`                       |

A recipe needs Python 3 and nothing beyond its standard library. It downloads its source once, into `~/.fleetfinch/sources`, and refuses a file whose SHA-256 is not the one written in the recipe. Only the folders a recipe names are taken out of an archive, and nothing from an archive is run.

A recipe has to make the same bytes every time, so that `--check` can tell a changed source from an unchanged one. The checksums in `patch.plist` come from those bytes, and so does what `fleetfinch patches check` expects to find on a device that has the upgrade.

`Patches.plist` is written by hand, because the order is a decision. `build.py` fails if it does not list exactly the folders that have a recipe.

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

### The upgrades to come

The order was worked out on 2026-11-29 from what each thing links against. Something a program only runs, such as the shell, is met by the version already installed, so it does not force an order. Only the first upgrade exists.

| Step     | Upgrade                                                      | To                                    | Needs first         |
| -------- | ------------------------------------------------------------ | ------------------------------------- | ------------------- |
| 1        | Root certificates                                            | 2026040100                            | nothing             |
| 2        | zlib                                                         | 1.4                                   | nothing             |
| 3        | OpenSSL                                                      | 4.1.0                                 | step 1              |
| 4        | OpenSSH                                                      | 10.6p2                                | steps 2 and 3       |
| 5 to 7   | ncurses, readline, bash                                      | 6.6, 8.3, 5.3.20                      | each the one before |
| 8 to 11  | bzip2, XZ Utils in place of lzma, gzip, tar                  | 1.0.8, 5.8.4, 1.15, 1.35              | nothing             |
| 12 to 17 | coreutils, sed, grep, findutils, diffutils, debianutils      | 9.12, 4.10, 3.12, 4.11.0, 3.12, 5.24  | nothing             |
| 18       | dpkg, with libmd                                             | 1.23.12                               | steps 2, 8 and 9    |
| 19 to 23 | OpenPAM, pam-modules, system-cmds, shell-cmds, uikittools-ng | 35, 217.100.6, 1042.120.1, 329, 2.1.8 | OpenPAM for two     |
| any time | Time zone data                                               | 2026f                                 | nothing             |

Eleven rows of the second chart cannot be upgraded by putting a file in place: zlib, bzip2, XZ Utils, libarchive, libiconv, ncurses, SQLite, libxml2, libxslt, ICU and libpcap are inside the shared library cache, which iOS loads before any file of the same name. The steps above build their own copies of the ones they need. Safari and WebKit have no upgrade to make, and `ppp` is Apple's own version of it, which only iOS uses.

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

- A build whose list named another build of iOS showed Not checked for each of the 14 recorded versions, highlighted none of them, and said in the footer which build the device runs. The versions read from the device, iOS, Safari, the certificates, the time zone data and the three packages, were unchanged.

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
