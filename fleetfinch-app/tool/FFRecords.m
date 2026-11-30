#import "FFRecords.h"

#import <fcntl.h>
#import <spawn.h>
#import <sys/stat.h>
#import <sys/wait.h>
#import <unistd.h>

extern char **environ;

NSString *const FFBasePackage = @"com.fleetfinch.base";

static NSString *const FFPackageFolder = @"/private/var/lib/dpkg";
static NSString *const FFRecordFolder = @"/private/var/FleetFinch/Records";
static NSString *const FFQueryTool = @"/usr/bin/dpkg-query";
static NSString *const FFStatusName = @"status";
static NSString *const FFAvailableName = @"available";
static NSString *const FFInfoName = @"info";
static NSString *const FFNameField = @"Package";
static NSString *const FFStateField = @"Status";
static NSString *const FFVersionField = @"Version";
static NSString *const FFInstalledState = @"install ok installed";
static NSString *const FFWritingSuffix = @".fleetfinch";
static NSString *const FFBusyProblem =
  @"another installer is using dpkg, so its records were left as they are";
static const mode_t FFRecordMode = 0644;

static NSArray<NSString *> *FFOldNames(void) {
  return @[ @"status-old", @"available-old" ];
}

static NSString *FFPackageFile(NSString *name) {
  return [FFPackageFolder stringByAppendingPathComponent:name];
}

static NSString *FFStoredFile(NSString *name) {
  return [FFRecordFolder stringByAppendingPathComponent:name];
}

static NSArray<NSString *> *FFBaseFiles(void) {
  NSMutableArray<NSString *> *files = [NSMutableArray new];
  for (NSString *kind in @[ @"list", @"md5sums" ]) {
    NSString *name = [FFBasePackage stringByAppendingPathExtension:kind];
    [files addObject:[FFPackageFile(FFInfoName) stringByAppendingPathComponent:name]];
  }
  return files;
}

static BOOL FFExists(NSString *file) {
  struct stat info;
  return lstat(file.fileSystemRepresentation, &info) == 0;
}

static NSString *FFReadText(NSString *file, NSStringEncoding *encoding) {
  NSData *data = [NSData dataWithContentsOfFile:file];
  if (data == nil) {
    return nil;
  }
  NSString *text = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
  *encoding = NSUTF8StringEncoding;
  if (text == nil) {
    text = [[NSString alloc] initWithData:data encoding:NSISOLatin1StringEncoding];
    *encoding = NSISOLatin1StringEncoding;
  }
  return text;
}

static BOOL FFWriteText(NSString *text, NSString *file, NSStringEncoding encoding) {
  NSData *data = [text dataUsingEncoding:encoding];
  NSString *writing = [file stringByAppendingString:FFWritingSuffix];
  if (data == nil) {
    return NO;
  }
  int handle =
    open(writing.fileSystemRepresentation, O_WRONLY | O_CREAT | O_TRUNC, FFRecordMode);
  if (handle < 0) {
    return NO;
  }
  const char *bytes = data.bytes;
  size_t left = data.length;
  BOOL written = YES;
  while (written && left > 0) {
    ssize_t wrote = write(handle, bytes, left);
    if (wrote < 0 && errno == EINTR) {
      continue;
    }
    written = wrote > 0;
    bytes += written ? wrote : 0;
    left -= written ? (size_t)wrote : 0;
  }
  written = written && fchmod(handle, FFRecordMode) == 0 && fsync(handle) == 0;
  close(handle);
  if (!written || rename(writing.fileSystemRepresentation, file.fileSystemRepresentation) != 0) {
    unlink(writing.fileSystemRepresentation);
    return NO;
  }
  return YES;
}

static NSArray<NSString *> *FFSplitStanzas(NSString *text) {
  NSMutableArray<NSString *> *stanzas = [NSMutableArray new];
  NSMutableArray<NSString *> *lines = [NSMutableArray new];
  for (NSString *line in [text componentsSeparatedByString:@"\n"]) {
    if (line.length > 0) {
      [lines addObject:line];
    } else if (lines.count > 0) {
      [stanzas addObject:[lines componentsJoinedByString:@"\n"]];
      [lines removeAllObjects];
    }
  }
  if (lines.count > 0) {
    [stanzas addObject:[lines componentsJoinedByString:@"\n"]];
  }
  return stanzas;
}

static NSString *FFJoinStanzas(NSArray<NSString *> *stanzas) {
  if (stanzas.count == 0) {
    return @"";
  }
  return [[stanzas componentsJoinedByString:@"\n\n"] stringByAppendingString:@"\n\n"];
}

static NSString *FFField(NSString *stanza, NSString *field) {
  NSString *prefix = [field stringByAppendingString:@":"];
  for (NSString *line in [stanza componentsSeparatedByString:@"\n"]) {
    if ([line hasPrefix:prefix]) {
      NSCharacterSet *space = [NSCharacterSet whitespaceCharacterSet];
      return [[line substringFromIndex:prefix.length] stringByTrimmingCharactersInSet:space];
    }
  }
  return nil;
}

static BOOL FFIsNamed(NSString *name, NSSet<NSString *> *names, NSArray<NSString *> *prefixes) {
  if (name == nil) {
    return NO;
  }
  if ([names containsObject:name]) {
    return YES;
  }
  for (NSString *prefix in prefixes) {
    if ([name hasPrefix:prefix]) {
      return YES;
    }
  }
  return NO;
}

static int FFLockPackages(void) {
  int handle = open(FFPackageFile(@"lock").fileSystemRepresentation, O_RDWR | O_CREAT, 0640);
  if (handle < 0) {
    return -1;
  }
  struct flock lock;
  memset(&lock, 0, sizeof(lock));
  lock.l_type = F_WRLCK;
  lock.l_whence = SEEK_SET;
  if (fcntl(handle, F_SETLK, &lock) != 0) {
    close(handle);
    return -1;
  }
  return handle;
}

static BOOL FFPackagesCanBeRead(void) {
  if (access(FFQueryTool.fileSystemRepresentation, X_OK) != 0) {
    return YES;
  }
  char *argv[] = {(char *)FFQueryTool.fileSystemRepresentation, "-W", NULL};
  posix_spawn_file_actions_t actions;
  posix_spawn_file_actions_init(&actions);
  posix_spawn_file_actions_addopen(&actions, STDOUT_FILENO, "/dev/null", O_WRONLY, 0);
  posix_spawn_file_actions_addopen(&actions, STDERR_FILENO, "/dev/null", O_WRONLY, 0);
  pid_t pid = 0;
  int status = -1;
  if (posix_spawn(&pid, argv[0], &actions, NULL, argv, environ) == 0) {
    while (waitpid(pid, &status, 0) < 0 && errno == EINTR) {
    }
  }
  posix_spawn_file_actions_destroy(&actions);
  return WIFEXITED(status) && WEXITSTATUS(status) == 0;
}

static NSString *FFBaseStanza(NSArray<NSString *> *provides, NSString *version) {
  NSMutableArray<NSString *> *lines = [NSMutableArray new];
  [lines addObject:[NSString stringWithFormat:@"%@: %@", FFNameField, FFBasePackage]];
  [lines addObject:@"Essential: yes"];
  [lines addObject:[NSString stringWithFormat:@"%@: %@", FFStateField, FFInstalledState]];
  [lines addObject:@"Priority: required"];
  [lines addObject:@"Section: System"];
  [lines addObject:@"Installed-Size: 0"];
  [lines addObject:@"Maintainer: FleetFinch"];
  [lines addObject:@"Architecture: iphoneos-arm"];
  [lines addObject:[NSString stringWithFormat:@"%@: %@", FFVersionField, version]];
  if (provides.count > 0) {
    [lines addObject:[@"Provides: " stringByAppendingString:[provides
                                                              componentsJoinedByString:@", "]]];
  }
  [lines addObject:@"Description: what Fleet Finch keeps of the software Cydia installed"];
  [lines addObject:@" The untether, OpenSSH, the shell with its commands, and dpkg. Fleet Finch"];
  [lines addObject:@" lifted them out of Cydia's packages and lists them in its app. This entry"];
  [lines addObject:@" owns no files, so removing it removes nothing."];
  [lines addObject:@"Name: Fleet Finch Base"];
  return [lines componentsJoinedByString:@"\n"];
}

static NSString *FFFilter(NSString *name, NSSet<NSString *> *names, NSArray<NSString *> *prefixes,
                          NSArray<NSString *> *provided, NSString *version,
                          NSArray<NSString *> **stored) {
  NSStringEncoding encoding = NSUTF8StringEncoding;
  NSStringEncoding storedEncoding = NSUTF8StringEncoding;
  NSString *text = FFReadText(FFPackageFile(name), &encoding);
  if (text == nil) {
    return [NSString stringWithFormat:@"dpkg's %@ file could not be read", name];
  }
  NSMutableArray<NSString *> *kept = [NSMutableArray new];
  NSMutableDictionary<NSString *, NSString *> *aside = [NSMutableDictionary new];
  NSMutableArray<NSString *> *order = [NSMutableArray new];
  NSString *before = FFReadText(FFStoredFile(name), &storedEncoding) ?: @"";
  for (NSString *stanza in FFSplitStanzas(before)) {
    NSString *package = FFField(stanza, FFNameField);
    if (package != nil && aside[package] == nil) {
      [order addObject:package];
      aside[package] = stanza;
    }
  }
  for (NSString *stanza in FFSplitStanzas(text)) {
    NSString *package = FFField(stanza, FFNameField);
    if ([package isEqualToString:FFBasePackage]) {
      continue;
    }
    if (!FFIsNamed(package, names, prefixes)) {
      [kept addObject:stanza];
      continue;
    }
    if (aside[package] == nil) {
      [order addObject:package];
    }
    aside[package] = stanza;
  }
  NSMutableArray<NSString *> *stanzas = [NSMutableArray new];
  NSMutableArray<NSString *> *provides = [NSMutableArray new];
  for (NSString *package in order) {
    NSString *stanza = aside[package];
    NSString *has = FFField(stanza, FFVersionField);
    [stanzas addObject:stanza];
    if ([provided containsObject:package] && has.length > 0 &&
        [FFField(stanza, FFStateField) isEqualToString:FFInstalledState]) {
      [provides addObject:[NSString stringWithFormat:@"%@ (= %@)", package, has]];
    }
  }
  if (!FFWriteText(FFJoinStanzas(stanzas), FFStoredFile(name), encoding)) {
    return [NSString stringWithFormat:@"the copy of dpkg's %@ file could not be written", name];
  }
  if (version != nil) {
    [provides sortUsingSelector:@selector(compare:)];
    [kept addObject:FFBaseStanza(provides, version)];
  }
  if (!FFWriteText(FFJoinStanzas(kept), FFPackageFile(name), encoding)) {
    return [NSString stringWithFormat:@"dpkg's %@ file could not be written", name];
  }
  if (stored != NULL) {
    *stored = stanzas;
  }
  return nil;
}

static NSString *FFUnfilter(NSString *name, NSUInteger *count) {
  NSStringEncoding encoding = NSUTF8StringEncoding;
  NSStringEncoding storedEncoding = NSUTF8StringEncoding;
  NSString *before = FFReadText(FFStoredFile(name), &storedEncoding);
  if (before == nil) {
    return nil;
  }
  NSString *text = FFReadText(FFPackageFile(name), &encoding);
  if (text == nil) {
    return [NSString stringWithFormat:@"dpkg's %@ file could not be read", name];
  }
  NSMutableArray<NSString *> *stanzas = [NSMutableArray new];
  NSMutableSet<NSString *> *present = [NSMutableSet new];
  for (NSString *stanza in FFSplitStanzas(text)) {
    NSString *package = FFField(stanza, FFNameField);
    if (![package isEqualToString:FFBasePackage]) {
      [stanzas addObject:stanza];
      [present addObject:package ?: @""];
    }
  }
  for (NSString *stanza in FFSplitStanzas(before)) {
    NSString *package = FFField(stanza, FFNameField);
    if (package != nil && ![present containsObject:package]) {
      [stanzas addObject:stanza];
      [present addObject:package];
      if (count != NULL) {
        *count += 1;
      }
    }
  }
  if (!FFWriteText(FFJoinStanzas(stanzas), FFPackageFile(name), encoding)) {
    return [NSString stringWithFormat:@"dpkg's %@ file could not be written", name];
  }
  return nil;
}

BOOL FFRecordsAreSetAside(void) {
  return FFExists(FFStoredFile(FFStatusName));
}

static NSString *FFWithProvides(NSString *stanza, NSDictionary<NSString *, NSString *> *versions) {
  NSString *prefix = @"Provides:";
  NSMutableArray<NSString *> *lines = [NSMutableArray new];
  for (NSString *line in [stanza componentsSeparatedByString:@"\n"]) {
    if (![line hasPrefix:prefix]) {
      [lines addObject:line];
      continue;
    }
    NSMutableArray<NSString *> *entries = [NSMutableArray new];
    NSCharacterSet *space = [NSCharacterSet whitespaceCharacterSet];
    NSString *listed = [line substringFromIndex:prefix.length];
    for (NSString *each in [listed componentsSeparatedByString:@","]) {
      NSString *entry = [each stringByTrimmingCharactersInSet:space];
      NSString *name = [entry componentsSeparatedByString:@" "].firstObject;
      if (name.length > 0 && versions[name] != nil) {
        entry = [NSString stringWithFormat:@"%@ (= %@)", name, versions[name]];
      }
      if (entry.length > 0) {
        [entries addObject:entry];
      }
    }
    NSString *joined = [entries componentsJoinedByString:@", "];
    [lines addObject:[@"Provides: " stringByAppendingString:joined]];
  }
  return [lines componentsJoinedByString:@"\n"];
}

NSString *FFRefreshBaseVersions(NSDictionary<NSString *, NSString *> *patched) {
  if (!FFRecordsAreSetAside()) {
    return nil;
  }
  NSStringEncoding storedEncoding = NSUTF8StringEncoding;
  NSMutableDictionary<NSString *, NSString *> *versions = [NSMutableDictionary new];
  NSString *before = FFReadText(FFStoredFile(FFStatusName), &storedEncoding) ?: @"";
  for (NSString *stanza in FFSplitStanzas(before)) {
    NSString *package = FFField(stanza, FFNameField);
    NSString *version = FFField(stanza, FFVersionField);
    if (package != nil && version.length > 0 &&
        [FFField(stanza, FFStateField) isEqualToString:FFInstalledState]) {
      versions[package] = version;
    }
  }
  [versions addEntriesFromDictionary:patched];
  int lock = FFLockPackages();
  if (lock < 0) {
    return FFBusyProblem;
  }
  NSStringEncoding encoding = NSUTF8StringEncoding;
  NSString *text = FFReadText(FFPackageFile(FFStatusName), &encoding);
  if (text == nil) {
    close(lock);
    return @"dpkg's status file could not be read";
  }
  NSMutableArray<NSString *> *stanzas = [NSMutableArray new];
  for (NSString *stanza in FFSplitStanzas(text)) {
    BOOL base = [FFField(stanza, FFNameField) isEqualToString:FFBasePackage];
    [stanzas addObject:base ? FFWithProvides(stanza, versions) : stanza];
  }
  NSString *fresh = FFJoinStanzas(stanzas);
  NSString *problem = nil;
  if (![fresh isEqualToString:text]) {
    if (!FFWriteText(fresh, FFPackageFile(FFStatusName), encoding)) {
      problem = @"dpkg's status file could not be written";
    } else if (!FFPackagesCanBeRead()) {
      FFWriteText(text, FFPackageFile(FFStatusName), encoding);
      problem = @"dpkg could not read its records with the new versions, so they were put back";
    }
  }
  close(lock);
  return problem;
}

static BOOL FFStanzaProvides(NSString *stanza, NSString *name) {
  NSCharacterSet *space = [NSCharacterSet whitespaceCharacterSet];
  for (NSString *each in [FFField(stanza, @"Provides") componentsSeparatedByString:@","]) {
    NSString *entry = [each stringByTrimmingCharactersInSet:space];
    if ([[entry componentsSeparatedByString:@" "].firstObject isEqualToString:name]) {
      return YES;
    }
  }
  return NO;
}

BOOL FFBaseProvides(NSString *name) {
  NSStringEncoding encoding = NSUTF8StringEncoding;
  NSString *text = FFReadText(FFPackageFile(FFStatusName), &encoding);
  for (NSString *stanza in FFSplitStanzas(text ?: @"")) {
    if ([FFField(stanza, FFNameField) isEqualToString:FFBasePackage]) {
      return FFStanzaProvides(stanza, name);
    }
  }
  return NO;
}

static NSString *FFStanzaProviding(NSString *stanza, NSString *entry) {
  NSString *prefix = @"Provides:";
  NSMutableArray<NSString *> *lines = [NSMutableArray new];
  BOOL added = NO;
  for (NSString *line in [stanza componentsSeparatedByString:@"\n"]) {
    if ([line hasPrefix:prefix] && !added) {
      NSCharacterSet *space = [NSCharacterSet whitespaceCharacterSet];
      NSString *listed = [[line substringFromIndex:prefix.length] stringByTrimmingCharactersInSet:space];
      [lines addObject:listed.length > 0
                         ? [NSString stringWithFormat:@"Provides: %@, %@", listed, entry]
                         : [@"Provides: " stringByAppendingString:entry]];
      added = YES;
    } else {
      [lines addObject:line];
    }
  }
  if (!added) {
    NSUInteger at = 0;
    while (at < lines.count && ![lines[at] hasPrefix:@"Description:"]) {
      at += 1;
    }
    [lines insertObject:[@"Provides: " stringByAppendingString:entry] atIndex:at];
  }
  return [lines componentsJoinedByString:@"\n"];
}

NSString *FFProvideOnBase(NSString *name, NSString *version) {
  int lock = FFLockPackages();
  if (lock < 0) {
    return FFBusyProblem;
  }
  NSStringEncoding encoding = NSUTF8StringEncoding;
  NSString *text = FFReadText(FFPackageFile(FFStatusName), &encoding);
  if (text == nil) {
    close(lock);
    return @"dpkg's status file could not be read";
  }
  NSString *entry = [NSString stringWithFormat:@"%@ (= %@)", name, version];
  NSMutableArray<NSString *> *stanzas = [NSMutableArray new];
  BOOL found = NO;
  for (NSString *stanza in FFSplitStanzas(text)) {
    BOOL base = [FFField(stanza, FFNameField) isEqualToString:FFBasePackage];
    found = found || base;
    [stanzas addObject:base && !FFStanzaProvides(stanza, name) ? FFStanzaProviding(stanza, entry)
                                                                 : stanza];
  }
  NSString *fresh = FFJoinStanzas(stanzas);
  NSString *problem = found ? nil : @"dpkg's records do not have Fleet Finch's own entry";
  if (problem == nil && ![fresh isEqualToString:text]) {
    if (!FFWriteText(fresh, FFPackageFile(FFStatusName), encoding)) {
      problem = @"dpkg's status file could not be written";
    } else if (!FFPackagesCanBeRead()) {
      FFWriteText(text, FFPackageFile(FFStatusName), encoding);
      problem = @"dpkg could not read its records with the new entry, so they were put back";
    }
  }
  close(lock);
  return problem;
}

NSDictionary<NSString *, NSString *> *FFInstalledPackages(void) {
  NSMutableDictionary<NSString *, NSString *> *installed = [NSMutableDictionary new];
  NSStringEncoding encoding = NSUTF8StringEncoding;
  NSString *text = FFReadText(FFPackageFile(FFStatusName), &encoding) ?: @"";
  for (NSString *stanza in FFSplitStanzas(text)) {
    NSString *package = FFField(stanza, FFNameField);
    NSString *version = FFField(stanza, FFVersionField);
    if (package != nil && version != nil &&
        [FFField(stanza, FFStateField) isEqualToString:FFInstalledState]) {
      installed[package] = version;
    }
  }
  return installed;
}

static void FFMoveInfo(NSString *from, NSString *to, NSSet<NSString *> *names,
                       NSArray<NSString *> *prefixes) {
  NSFileManager *manager = [NSFileManager defaultManager];
  for (NSString *file in [manager contentsOfDirectoryAtPath:from error:NULL]) {
    NSString *package = file.stringByDeletingPathExtension;
    if (names != nil && !FFIsNamed(package, names, prefixes)) {
      continue;
    }
    NSString *source = [from stringByAppendingPathComponent:file];
    NSString *target = [to stringByAppendingPathComponent:file];
    if (names == nil && FFExists(target)) {
      unlink(source.fileSystemRepresentation);
    } else {
      rename(source.fileSystemRepresentation, target.fileSystemRepresentation);
    }
  }
}

NSString *FFSetRecordsAside(NSArray<NSString *> *names, NSArray<NSString *> *prefixes,
                            NSArray<NSString *> *provided, NSString *version, NSUInteger *count) {
  NSFileManager *manager = [NSFileManager defaultManager];
  NSSet<NSString *> *named = [NSSet setWithArray:names];
  NSString *info = FFStoredFile(FFInfoName);
  if (![manager createDirectoryAtPath:info
          withIntermediateDirectories:YES
                           attributes:@{NSFilePosixPermissions : @0755}
                                error:NULL]) {
    return @"the folder for dpkg's records could not be made";
  }
  int lock = FFLockPackages();
  if (lock < 0) {
    return FFBusyProblem;
  }
  NSArray<NSString *> *stored = nil;
  NSString *problem = FFFilter(FFStatusName, named, prefixes, provided, version, &stored);
  if (problem == nil && FFExists(FFPackageFile(FFAvailableName))) {
    problem = FFFilter(FFAvailableName, named, prefixes, @[], nil, NULL);
  }
  if (problem == nil) {
    for (NSString *old in FFOldNames()) {
      if (FFExists(FFPackageFile(old))) {
        rename(FFPackageFile(old).fileSystemRepresentation,
               FFStoredFile(old).fileSystemRepresentation);
      }
    }
    FFMoveInfo(FFPackageFile(FFInfoName), info, named, prefixes);
    FFWriteText(@"/.\n", FFBaseFiles()[0], NSUTF8StringEncoding);
    FFWriteText(@"", FFBaseFiles()[1], NSUTF8StringEncoding);
  }
  close(lock);
  if (problem != nil) {
    FFReturnRecords(NULL);
    return [problem stringByAppendingString:@", so its records were left as they were"];
  }
  if (!FFPackagesCanBeRead()) {
    FFReturnRecords(NULL);
    return @"dpkg could not read its records once Cydia's were set aside, so they were put back";
  }
  if (count != NULL) {
    *count = stored.count;
  }
  return problem;
}

NSString *FFReturnRecords(NSUInteger *count) {
  if (!FFExists(FFRecordFolder)) {
    return nil;
  }
  int lock = FFLockPackages();
  if (lock < 0) {
    return FFBusyProblem;
  }
  NSString *problem = FFUnfilter(FFStatusName, count);
  if (problem == nil) {
    problem = FFUnfilter(FFAvailableName, NULL);
  }
  if (problem == nil) {
    for (NSString *old in FFOldNames()) {
      if (!FFExists(FFStoredFile(old))) {
        continue;
      }
      if (FFExists(FFPackageFile(old))) {
        unlink(FFStoredFile(old).fileSystemRepresentation);
      } else {
        rename(FFStoredFile(old).fileSystemRepresentation,
               FFPackageFile(old).fileSystemRepresentation);
      }
    }
    FFMoveInfo(FFStoredFile(FFInfoName), FFPackageFile(FFInfoName), nil, nil);
    for (NSString *file in FFBaseFiles()) {
      unlink(file.fileSystemRepresentation);
    }
    [[NSFileManager defaultManager] removeItemAtPath:FFRecordFolder error:NULL];
  }
  close(lock);
  return problem;
}
