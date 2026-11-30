#import "FFPatcher.h"

#import <CommonCrypto/CommonDigest.h>
#import <Security/Security.h>
#import <dlfcn.h>
#import <fcntl.h>
#import <poll.h>
#import <signal.h>
#import <spawn.h>
#import <sys/resource.h>
#import <sys/stat.h>
#import <sys/wait.h>
#import <unistd.h>

#import "FFCleaner.h"
#import "FFCleanup.h"
#import "FFCopy.h"
#import "FFHealth.h"
#import "FFPatches.h"
#import "FFRecords.h"

OSStatus SecTrustGetOTAPKIAssetVersionNumber(int *versionNumber);

static NSString *const FFBackSuffix = @".ffback";
static NSString *const FFHelperProgram = @"/usr/bin/fleetfinch";
static NSString *const FFShell = @"/bin/sh";
static NSString *const FFLoadsVerb = @"loads";
static NSString *const FFLoadsCall = @"call";
static NSString *const FFLoadsVariable = @"variable";
static NSString *const FFLoadsExists = @"exists";
static const size_t FFChunk = 65536;
static const size_t FFOutputLimit = 65536;
static const uint64_t FFRoomToSpare = 4 * 1024 * 1024;
static const unsigned FFEndTries = 25;
static const useconds_t FFEndEvery = 200000;
static const unsigned FFCheckTries = 20;
static const unsigned FFFolderMode = 0755;
static const unsigned FFRecordMode = 0644;
static const unsigned FFLinkMode = 0755;
static const NSTimeInterval FFRunLimit = 30;
static const NSTimeInterval FFScriptLimit = 60;
static const NSTimeInterval FFLoadLimit = 20;
static const int FFPollMilliseconds = 250;
static const NSUInteger FFShownOutput = 300;
static const useconds_t FFReapEvery = 100000;
static const int FFCheckNiceness = 0;

static NSString *FFCounted(NSUInteger count, NSString *one, NSString *many) {
  return [NSString stringWithFormat:@"%lu %@", (unsigned long)count, count == 1 ? one : many];
}

static NSString *FFThingsCount(NSUInteger count) {
  return FFCounted(count, @"thing", @"things");
}

static NSString *FFUpgrades(NSUInteger count) {
  return FFCounted(count, @"upgrade", @"upgrades");
}

static NSString *FFDigestOfFile(NSString *path) {
  struct stat info;
  if (lstat(path.fileSystemRepresentation, &info) != 0 || !S_ISREG(info.st_mode)) {
    return nil;
  }
  int handle = open(path.fileSystemRepresentation, O_RDONLY);
  if (handle < 0) {
    return nil;
  }
  CC_SHA256_CTX context;
  CC_SHA256_Init(&context);
  unsigned char *buffer = malloc(FFChunk);
  ssize_t got = 0;
  while ((got = read(handle, buffer, FFChunk)) > 0) {
    CC_SHA256_Update(&context, buffer, (CC_LONG)got);
  }
  free(buffer);
  close(handle);
  if (got < 0) {
    return nil;
  }
  unsigned char digest[CC_SHA256_DIGEST_LENGTH];
  CC_SHA256_Final(digest, &context);
  NSMutableString *text = [NSMutableString new];
  for (size_t index = 0; index < sizeof(digest); index++) {
    [text appendFormat:@"%02x", digest[index]];
  }
  return text;
}

static BOOL FFIsInPlace(FFPatchFile *file) {
  struct stat info;
  return lstat(file.path.fileSystemRepresentation, &info) == 0 && S_ISREG(info.st_mode) &&
         (info.st_mode & 07777) == file.mode && info.st_uid == file.owner &&
         info.st_gid == file.group && [FFDigestOfFile(file.path) isEqualToString:file.digest];
}

static NSString *FFTargetOf(NSString *path) {
  char target[PATH_MAX];
  ssize_t length = readlink(path.fileSystemRepresentation, target, sizeof(target) - 1);
  if (length < 0) {
    return nil;
  }
  target[length] = '\0';
  return @(target);
}

static BOOL FFLinkIsInPlace(FFPatchLink *link) {
  struct stat info;
  return lstat(link.path.fileSystemRepresentation, &info) == 0 && S_ISLNK(info.st_mode) &&
         [FFTargetOf(link.path) isEqualToString:link.target];
}

static BOOL FFIsGone(NSString *path) {
  struct stat info;
  return lstat(path.fileSystemRepresentation, &info) != 0 && errno == ENOENT;
}

static NSMutableDictionary *FFPatchJournal(void) {
  NSDictionary *saved = FFReadPatchJournal();
  NSMutableDictionary *journal = CFBridgingRelease(CFPropertyListCreateDeepCopy(
    kCFAllocatorDefault, (__bridge CFDictionaryRef)saved, kCFPropertyListMutableContainers));
  if (![journal[@"patches"] isKindOfClass:[NSMutableArray class]]) {
    journal[@"patches"] = [NSMutableArray new];
  }
  return journal;
}

static BOOL FFWritePatchJournal(NSDictionary *journal) {
  return [journal writeToFile:FFPatchJournalPath atomically:YES] &&
         chmod(FFPatchJournalPath.fileSystemRepresentation, FFRecordMode) == 0;
}

static NSMutableDictionary *FFOpenRecord(NSMutableDictionary *journal, NSString *identifier) {
  NSMutableDictionary *found = nil;
  for (NSMutableDictionary *record in journal[@"patches"]) {
    if ([record[@"id"] isEqual:identifier] && record[@"undone"] == nil) {
      found = record;
    }
  }
  return found;
}

static NSString *FFKeptCopy(NSString *identifier, NSString *version, NSString *path) {
  NSString *folder = [[FFPatchedFolder stringByAppendingPathComponent:identifier]
    stringByAppendingPathComponent:version];
  return [folder stringByAppendingString:path];
}

static NSString *FFMakeFolders(NSString *folder, NSMutableArray<NSString *> *made) {
  NSMutableArray<NSString *> *missing = [NSMutableArray new];
  NSString *each = folder;
  struct stat info;
  while (each.length > 1 && lstat(each.fileSystemRepresentation, &info) != 0) {
    [missing insertObject:each atIndex:0];
    each = each.stringByDeletingLastPathComponent;
  }
  for (NSString *one in missing) {
    if (mkdir(one.fileSystemRepresentation, FFFolderMode) != 0) {
      return [NSString stringWithFormat:@"the folder %@ could not be made: %s", one,
                                        strerror(errno)];
    }
    chown(one.fileSystemRepresentation, 0, 0);
    [made addObject:one];
  }
  return nil;
}

static NSString *FFPlace(FFPatchFile *file) {
  NSString *part = [file.path stringByAppendingString:FFPartSuffix];
  unlink(part.fileSystemRepresentation);
  int from = open(file.source.fileSystemRepresentation, O_RDONLY);
  if (from < 0) {
    return [NSString stringWithFormat:@"%@ could not be read: %s", file.source, strerror(errno)];
  }
  int to = open(part.fileSystemRepresentation, O_WRONLY | O_CREAT | O_EXCL, 0600);
  if (to < 0) {
    NSString *problem = [NSString stringWithFormat:@"%@ could not be written: %s", file.path,
                                                   strerror(errno)];
    close(from);
    return problem;
  }
  unsigned char *buffer = malloc(FFChunk);
  BOOL whole = YES;
  ssize_t got = 0;
  while (whole && (got = read(from, buffer, FFChunk)) > 0) {
    ssize_t put = 0;
    while (whole && put < got) {
      ssize_t wrote = write(to, buffer + put, (size_t)(got - put));
      whole = wrote > 0;
      put += whole ? wrote : 0;
    }
  }
  whole = whole && got == 0 && fchown(to, file.owner, file.group) == 0 &&
          fchmod(to, (mode_t)file.mode) == 0 && fsync(to) == 0;
  NSString *problem = whole ? nil
                            : [NSString stringWithFormat:@"%@ could not be written: %s",
                                                         file.path, strerror(errno)];
  free(buffer);
  close(from);
  close(to);
  if (problem == nil && ![FFDigestOfFile(part) isEqualToString:file.digest]) {
    problem = [NSString stringWithFormat:@"the new %@ did not come out the same as the one that "
                                         @"came with the app",
                                         file.path];
  }
  if (problem == nil && rename(part.fileSystemRepresentation, file.path.fileSystemRepresentation)) {
    problem = [NSString stringWithFormat:@"the new file could not be named %@: %s", file.path,
                                         strerror(errno)];
  }
  if (problem != nil) {
    unlink(part.fileSystemRepresentation);
  }
  return problem;
}

static NSString *FFPlaceLink(FFPatchLink *link) {
  NSString *part = [link.path stringByAppendingString:FFPartSuffix];
  unlink(part.fileSystemRepresentation);
  if (symlink(link.target.fileSystemRepresentation, part.fileSystemRepresentation) != 0) {
    return [NSString stringWithFormat:@"the link %@ could not be made: %s", link.path,
                                      strerror(errno)];
  }
  lchown(part.fileSystemRepresentation, 0, 0);
  lchmod(part.fileSystemRepresentation, FFLinkMode);
  if (rename(part.fileSystemRepresentation, link.path.fileSystemRepresentation) != 0) {
    NSString *problem = [NSString stringWithFormat:@"the new link could not be named %@: %s",
                                                   link.path, strerror(errno)];
    unlink(part.fileSystemRepresentation);
    return problem;
  }
  return FFLinkIsInPlace(link)
           ? nil
           : [NSString stringWithFormat:@"the link %@ did not come out as listed", link.path];
}

static void FFRestartPrograms(NSArray *programs) {
  for (NSString *program in programs) {
    NSArray<NSNumber *> *running = FFProcessesUnder(program);
    if (running.count == 0) {
      continue;
    }
    for (NSNumber *process in running) {
      kill(process.intValue, SIGTERM);
    }
    BOOL ended = NO;
    for (unsigned attempt = 0; attempt < FFEndTries && !ended; attempt++) {
      usleep(FFEndEvery);
      ended = YES;
      for (NSNumber *process in FFProcessesUnder(program)) {
        ended = ended && ![running containsObject:process];
      }
    }
    if (!ended) {
      for (NSNumber *process in running) {
        kill(process.intValue, SIGKILL);
      }
    }
    FFSay(@"Ended %@ so that it starts again and reads its files anew.",
          program.lastPathComponent);
  }
}

static int FFLoadedTrustStore(void) {
  int found = 0;
  SecTrustGetOTAPKIAssetVersionNumber(&found);
  return found;
}

static NSString *FFRun(NSString *program, NSArray<NSString *> *arguments, NSTimeInterval limit,
                       int *status, NSString **output) {
  int pipes[2];
  if (pipe(pipes) != 0) {
    return [NSString stringWithFormat:@"could not be started: %s", strerror(errno)];
  }
  posix_spawn_file_actions_t actions;
  posix_spawn_file_actions_init(&actions);
  posix_spawn_file_actions_addopen(&actions, STDIN_FILENO, "/dev/null", O_RDONLY, 0);
  posix_spawn_file_actions_adddup2(&actions, pipes[1], STDOUT_FILENO);
  posix_spawn_file_actions_adddup2(&actions, pipes[1], STDERR_FILENO);
  posix_spawn_file_actions_addclose(&actions, pipes[0]);
  posix_spawn_file_actions_addclose(&actions, pipes[1]);
  posix_spawnattr_t attributes;
  posix_spawnattr_init(&attributes);
  posix_spawnattr_setflags(&attributes, POSIX_SPAWN_SETPGROUP);
  posix_spawnattr_setpgroup(&attributes, 0);
  NSMutableArray<NSString *> *words = [NSMutableArray arrayWithObject:program];
  [words addObjectsFromArray:arguments];
  char **argv = calloc(words.count + 1, sizeof(char *));
  for (NSUInteger index = 0; index < words.count; index++) {
    argv[index] = strdup(words[index].UTF8String);
  }
  char *envp[] = {
    "PATH=/usr/bin:/bin:/usr/sbin:/sbin", "HOME=/var/root", "TMPDIR=/tmp", "TERM=dumb", NULL,
  };
  pid_t child = 0;
  int failed = posix_spawn(&child, program.fileSystemRepresentation, &actions, &attributes, argv,
                           envp);
  for (NSUInteger index = 0; index < words.count; index++) {
    free(argv[index]);
  }
  free(argv);
  posix_spawn_file_actions_destroy(&actions);
  posix_spawnattr_destroy(&attributes);
  close(pipes[1]);
  if (failed != 0) {
    close(pipes[0]);
    return [NSString stringWithFormat:@"could not be started: %s", strerror(failed)];
  }
  setpriority(PRIO_PROCESS, child, FFCheckNiceness);
  NSMutableData *collected = [NSMutableData new];
  NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow:limit];
  BOOL ended = NO;
  BOOL late = NO;
  char *buffer = malloc(FFChunk);
  while (!ended) {
    if (deadline.timeIntervalSinceNow <= 0) {
      late = YES;
      break;
    }
    struct pollfd watch = {.fd = pipes[0], .events = POLLIN};
    int ready = poll(&watch, 1, FFPollMilliseconds);
    if (ready > 0) {
      ssize_t got = read(pipes[0], buffer, FFChunk);
      if (got > 0 && collected.length < FFOutputLimit) {
        [collected appendBytes:buffer length:MIN((size_t)got, FFOutputLimit - collected.length)];
      }
      ended = got <= 0;
    } else if (ready < 0 && errno != EINTR) {
      ended = YES;
    }
  }
  free(buffer);
  close(pipes[0]);
  int code = 0;
  pid_t reaped = 0;
  while (!late && (reaped = waitpid(child, &code, WNOHANG)) == 0) {
    late = deadline.timeIntervalSinceNow <= 0;
    if (!late) {
      usleep(FFReapEvery);
    }
  }
  if (late) {
    kill(-child, SIGKILL);
    kill(child, SIGKILL);
    while (waitpid(child, &code, 0) < 0 && errno == EINTR) {
    }
  }
  *output = [[NSString alloc] initWithData:collected encoding:NSUTF8StringEncoding]
              ?: [[NSString alloc] initWithData:collected encoding:NSISOLatin1StringEncoding];
  if (late) {
    return [NSString stringWithFormat:@"did not finish within %.0f seconds", limit];
  }
  if (!WIFEXITED(code)) {
    return [NSString stringWithFormat:@"ended by signal %d", WTERMSIG(code)];
  }
  *status = WEXITSTATUS(code);
  return nil;
}

static NSString *FFShort(NSString *text) {
  NSString *flat = [[text stringByReplacingOccurrencesOfString:@"\n" withString:@" "]
    stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
  return flat.length > FFShownOutput ? [[flat substringToIndex:FFShownOutput]
                                         stringByAppendingString:@"…"]
                                     : flat;
}

static NSString *FFText(id value) {
  return [value isKindOfClass:[NSString class]] && [value length] > 0 ? value : nil;
}

static NSArray<NSString *> *FFWords(id value) {
  NSMutableArray<NSString *> *words = [NSMutableArray new];
  for (id each in [value isKindOfClass:[NSArray class]] ? value : @[]) {
    if ([each isKindOfClass:[NSString class]]) {
      [words addObject:each];
    }
  }
  return words;
}

static BOOL FFIsInsideFolder(NSString *relative) {
  if (relative.length == 0 || [relative hasPrefix:@"/"]) {
    return NO;
  }
  for (NSString *part in [relative componentsSeparatedByString:@"/"]) {
    if (part.length == 0 || [part isEqualToString:@"."] || [part isEqualToString:@".."]) {
      return NO;
    }
  }
  return YES;
}

static NSString *FFFailedTrustCheck(NSDictionary *check) {
  int wanted = [check[@"version"] intValue];
  int found = 0;
  for (unsigned attempt = 0; attempt < FFCheckTries && found != wanted; attempt++) {
    if (attempt > 0) {
      sleep(1);
    }
    found = FFLoadedTrustStore();
  }
  if (found != wanted) {
    return [NSString stringWithFormat:@"iOS says the certificates it trusts are version %d, "
                                      @"not %d",
                                      found, wanted];
  }
  FFSay(@"iOS has loaded the certificates it trusts as version %d.", found);
  return nil;
}

static NSString *FFFailedCheck(FFPatch *patch) {
  for (NSDictionary *check in patch.checks) {
    NSString *kind = [check[@"kind"] description];
    if ([kind isEqualToString:FFCheckTrustStore]) {
      NSString *problem = FFFailedTrustCheck(check);
      if (problem != nil) {
        return problem;
      }
      continue;
    }
    NSString *program = nil;
    NSArray<NSString *> *arguments = @[];
    NSString *named = nil;
    NSTimeInterval limit = FFRunLimit;
    if ([kind isEqualToString:FFCheckRuns]) {
      program = FFText(check[@"program"]);
      arguments = FFWords(check[@"arguments"]);
      named = [[@[ program.lastPathComponent ?: @"?" ] arrayByAddingObjectsFromArray:arguments]
        componentsJoinedByString:@" "];
    } else if ([kind isEqualToString:FFCheckScript]) {
      NSString *script = FFText(check[@"path"]);
      if (!FFIsInsideFolder(script)) {
        return @"a check names a script outside the upgrade's folder";
      }
      program = FFShell;
      arguments = @[ [patch.folder stringByAppendingPathComponent:script] ];
      named = script;
      limit = FFScriptLimit;
    } else if ([kind isEqualToString:FFCheckLoads]) {
      NSString *library = FFText(check[@"library"]);
      NSString *symbol = FFText(check[@"symbol"]);
      if (library == nil || symbol == nil) {
        return @"a check of a library does not name the library and a symbol";
      }
      NSString *how = [check[@"call"] isEqual:@NO]          ? FFLoadsExists
                      : [check[@"variable"] boolValue] ? FFLoadsVariable
                                                       : FFLoadsCall;
      program = FFHelperProgram;
      arguments = @[ FFListPatches, FFLoadsVerb, library, symbol, how ];
      named = [NSString stringWithFormat:@"%@ in %@", symbol, library.lastPathComponent];
      limit = FFLoadLimit;
    } else {
      return [NSString stringWithFormat:@"this version of Fleet Finch does not know its check "
                                        @"“%@”",
                                        kind];
    }
    if (program == nil) {
      return @"a check does not name the program it runs";
    }
    int status = -1;
    NSString *output = @"";
    NSString *problem = FFRun(program, arguments, limit, &status, &output);
    int wanted = [check[@"status"] respondsToSelector:@selector(intValue)]
                   ? [check[@"status"] intValue]
                   : 0;
    NSString *prints = FFText(check[@"prints"]);
    if (problem == nil && status != wanted) {
      problem = [NSString stringWithFormat:@"ended with status %d, not %d", status, wanted];
    }
    if (problem == nil && prints != nil && [output rangeOfString:prints].location == NSNotFound) {
      problem = [NSString stringWithFormat:@"did not print “%@”", prints];
    }
    if (problem != nil) {
      NSString *said = output.length > 0 ? [@"; it said: " stringByAppendingString:FFShort(output)]
                                         : @"";
      return [NSString stringWithFormat:@"its check “%@” %@%@", named, problem, said];
    }
    FFSay(@"Check passed: %@.", named);
  }
  return nil;
}

static NSMutableDictionary *FFEntryOf(NSMutableDictionary *record, NSString *path) {
  for (NSMutableDictionary *entry in record[@"files"]) {
    if ([entry[@"path"] isEqual:path]) {
      return entry;
    }
  }
  return nil;
}

static NSString *FFKeepOld(FFPatch *patch, NSString *path, NSString *kind,
                           NSMutableDictionary *record, NSMutableDictionary *journal) {
  if (FFEntryOf(record, path) != nil) {
    return nil;
  }
  struct stat info;
  BOOL had = lstat(path.fileSystemRepresentation, &info) == 0;
  if (had && S_ISDIR(info.st_mode)) {
    return [NSString stringWithFormat:@"%@ is a folder", path];
  }
  if (had && !S_ISREG(info.st_mode) && !S_ISLNK(info.st_mode)) {
    return [NSString stringWithFormat:@"%@ is neither a file nor a link", path];
  }
  NSString *problem = nil;
  if (had) {
    NSString *kept = FFKeptCopy(patch.identifier, patch.version, path);
    [[NSFileManager defaultManager] removeItemAtPath:kept error:NULL];
    problem = FFCopyTree(path, kept);
  } else if (![kind isEqualToString:FFEntryRemove]) {
    problem = FFMakeFolders(path.stringByDeletingLastPathComponent, record[@"made"]);
  }
  if (problem != nil) {
    return problem;
  }
  [record[@"files"] addObject:[@{@"path" : path, @"had" : @(had), @"kind" : kind} mutableCopy]];
  return FFWritePatchJournal(journal) ? nil : @"its record could not be written";
}

static NSString *FFMissingNeed(FFPatch *patch, NSDictionary *journal,
                               NSArray<FFPatch *> *bundled, NSArray<FFPatch *> *before) {
  for (NSString *need in patch.needs) {
    FFPatch *needed = nil;
    for (FFPatch *each in bundled) {
      needed = [each.identifier isEqualToString:need] ? each : needed;
    }
    if (needed == nil) {
      return [NSString stringWithFormat:@"%@ needs %@, which did not come with this version",
                                        patch.name, need];
    }
    if (!FFPatchIsInstalled(journal, needed) && ![before containsObject:needed]) {
      return [NSString stringWithFormat:@"%@ needs %@, which is not installed", patch.name,
                                        needed.name];
    }
  }
  return nil;
}

static void FFRefreshProvides(void) {
  NSString *problem =
    FFRefreshBaseVersions(FFPatchedVersions(FFBundledPatches(), FFReadPatchJournal()));
  if (problem != nil) {
    FFSay(@"dpkg's entry for what Fleet Finch keeps still names the earlier versions: %@.",
          problem);
  }
}

static NSString *FFChangedHere(FFPatch *patch, NSDictionary *record) {
  for (FFPatchFile *file in patch.files) {
    if (file.expects.count == 0 || FFEntryOf((NSMutableDictionary *)record, file.path) != nil) {
      continue;
    }
    NSString *here = FFDigestOfFile(file.path);
    if (here != nil && ![file.expects containsObject:here] && ![here isEqualToString:file.digest]) {
      return [NSString stringWithFormat:@"%@ has been changed on this device, and the upgrade "
                                        @"replaces it only as it came; nothing was changed",
                                        file.path];
    }
  }
  return nil;
}

static NSString *FFInstallOne(FFPatch *patch) {
  uint64_t bytes = 0;
  for (FFPatchFile *file in patch.files) {
    if (![FFDigestOfFile(file.source) isEqualToString:file.digest]) {
      return [NSString stringWithFormat:@"the %@ that came with the app is not the file the "
                                        @"upgrade lists",
                                        file.path.lastPathComponent];
    }
    bytes += file.size;
  }
  if (FFRoomAt(@"/") < bytes + FFRoomToSpare) {
    return [NSString stringWithFormat:@"the system volume has no room for its %@",
                                      FFFormatBytes(bytes)];
  }
  NSMutableDictionary *journal = FFPatchJournal();
  NSString *missing = FFMissingNeed(patch, journal, FFBundledPatches(), @[]);
  if (missing != nil) {
    return missing;
  }
  NSMutableDictionary *record = FFOpenRecord(journal, patch.identifier);
  NSString *changed = FFChangedHere(patch, record[@"at"] == nil ? record : nil);
  if (changed != nil) {
    return changed;
  }
  if (record == nil || record[@"at"] != nil) {
    record = [NSMutableDictionary new];
    record[@"id"] = patch.identifier;
    record[@"title"] = patch.title;
    record[@"version"] = patch.version;
    record[@"begun"] = [NSDate date];
    record[@"reach"] = FFReach();
    record[@"restarts"] = patch.restarts;
    record[@"files"] = [NSMutableArray new];
    record[@"made"] = [NSMutableArray new];
    [journal[@"patches"] addObject:record];
  }
  if (!FFWritePatchJournal(journal)) {
    return @"its record could not be written";
  }
  for (FFPatchFile *file in patch.files) {
    @autoreleasepool {
      NSString *problem = FFKeepOld(patch, file.path, FFEntryFile, record, journal);
      if (problem == nil && !FFIsInPlace(file)) {
        problem = FFPlace(file);
      }
      if (problem != nil) {
        return problem;
      }
    }
  }
  for (FFPatchLink *link in patch.links) {
    @autoreleasepool {
      NSString *problem = FFKeepOld(patch, link.path, FFEntryLink, record, journal);
      if (problem == nil && !FFLinkIsInPlace(link)) {
        problem = FFPlaceLink(link);
      }
      if (problem != nil) {
        return problem;
      }
    }
  }
  for (NSString *path in patch.removes) {
    @autoreleasepool {
      NSString *problem = FFKeepOld(patch, path, FFEntryRemove, record, journal);
      if (problem == nil && !FFIsGone(path) && unlink(path.fileSystemRepresentation) != 0) {
        problem = [NSString stringWithFormat:@"%@ could not be taken away: %s", path,
                                             strerror(errno)];
      }
      if (problem != nil) {
        return problem;
      }
    }
  }
  FFRestartPrograms(patch.restarts);
  NSString *failed = FFFailedCheck(patch);
  if (failed != nil) {
    return failed;
  }
  for (FFPatchFile *file in patch.files) {
    if (!FFIsInPlace(file)) {
      return [NSString stringWithFormat:@"%@ is not the file the upgrade put there", file.path];
    }
  }
  for (FFPatchLink *link in patch.links) {
    if (!FFLinkIsInPlace(link)) {
      return [NSString stringWithFormat:@"%@ is not the link the upgrade made", link.path];
    }
  }
  record[@"at"] = [NSDate date];
  if (!FFWritePatchJournal(journal)) {
    return @"its record could not be written";
  }
  FFRefreshProvides();
  return nil;
}

static NSUInteger FFUndoRecord(NSMutableDictionary *record, NSString *why,
                               NSMutableArray<NSString *> *problems) {
  NSFileManager *manager = [NSFileManager defaultManager];
  NSString *identifier = record[@"id"];
  NSUInteger before = problems.count;
  NSUInteger back = 0;
  for (NSDictionary *entry in [record[@"files"] reverseObjectEnumerator]) {
    NSString *path = entry[@"path"];
    if (![entry[@"had"] boolValue]) {
      if ([entry[@"kind"] isEqual:FFEntryRemove] || unlink(path.fileSystemRepresentation) == 0 ||
          errno == ENOENT) {
        back++;
      } else {
        [problems addObject:[NSString stringWithFormat:@"%@ could not be taken away: %s", path,
                                                       strerror(errno)]];
      }
      continue;
    }
    NSString *kept = FFKeptCopy(identifier, record[@"version"], path);
    NSString *part = [path stringByAppendingString:FFBackSuffix];
    struct stat info;
    NSString *problem = nil;
    if (lstat(kept.fileSystemRepresentation, &info) != 0) {
      problem = @"its kept copy is gone";
    } else {
      [manager removeItemAtPath:part error:NULL];
      problem = FFCopyTree(kept, part);
      if (problem == nil &&
          rename(part.fileSystemRepresentation, path.fileSystemRepresentation) != 0) {
        problem = [NSString stringWithFormat:@"it could not be named again: %s", strerror(errno)];
        [manager removeItemAtPath:part error:NULL];
      }
      if (problem == nil && !FFSameTree(kept, path)) {
        problem = @"it did not come back the same as its kept copy";
      }
    }
    if (problem != nil) {
      [problems addObject:[NSString stringWithFormat:@"%@ was not put back: %@", path, problem]];
      continue;
    }
    [manager removeItemAtPath:kept error:NULL];
    FFPruneEmptyFolders(kept.stringByDeletingLastPathComponent, FFPatchedFolder);
    back++;
  }
  for (NSString *folder in [record[@"made"] reverseObjectEnumerator]) {
    rmdir(folder.fileSystemRepresentation);
  }
  if (problems.count == before) {
    record[@"undone"] = [NSDate date];
    record[@"why"] = why;
  }
  FFRestartPrograms(record[@"restarts"]);
  return back;
}

static NSUInteger FFUndoPatch(NSString *identifier, NSString *why,
                              NSMutableArray<NSString *> *problems) {
  NSMutableDictionary *journal = FFPatchJournal();
  NSMutableDictionary *record = FFOpenRecord(journal, identifier);
  if (record == nil) {
    return 0;
  }
  NSUInteger back = FFUndoRecord(record, why, problems);
  if (!FFWritePatchJournal(journal)) {
    [problems addObject:@"The record of upgrades could not be written."];
  }
  FFRefreshProvides();
  FFSay(@"Put back %@ that %@ %@ had changed %@.", FFThingsCount(back), record[@"title"],
        record[@"version"], why);
  return back;
}

static void FFFinishPatches(NSString *verb, NSString *result, NSArray<NSString *> *problems) {
  FFProgress(@{
    @"running" : @NO,
    @"list" : FFListPatches,
    @"verb" : verb,
    @"finished" : [NSDate date],
    @"result" : result,
    @"problems" : problems,
  });
}

static void FFTickPatches(NSString *verb, NSUInteger done, NSUInteger total, NSString *current,
                          NSDate *started) {
  FFProgress(@{
    @"running" : @YES,
    @"list" : FFListPatches,
    @"verb" : verb,
    @"done" : @(done),
    @"total" : @(total),
    @"current" : current,
    @"started" : started,
  });
}

static NSString *FFRefuseOrder(NSArray<FFPatch *> *wanted, NSDictionary *journal,
                               NSArray<FFPatch *> *bundled) {
  NSMutableArray<FFPatch *> *before = [NSMutableArray new];
  for (FFPatch *patch in wanted) {
    NSString *missing = FFMissingNeed(patch, journal, bundled, before);
    if (missing != nil) {
      return missing;
    }
    [before addObject:patch];
  }
  return nil;
}

int FFInstallPatches(NSArray<NSString *> *words) {
  NSDictionary *journal = FFReadPatchJournal();
  NSArray<FFPatch *> *bundled = FFBundledPatches();
  NSMutableArray<FFPatch *> *wanted = [NSMutableArray new];
  for (FFPatch *patch in bundled) {
    if ((words.count == 0 || [words containsObject:patch.identifier]) &&
        !FFPatchIsInstalled(journal, patch)) {
      [wanted addObject:patch];
    }
  }
  if (wanted.count == 0) {
    NSString *result = @"Every upgrade that came with this version of Fleet Finch is installed.";
    FFSay(@"%@", result);
    FFFinishPatches(FFVerbInstall, result, @[]);
    return 0;
  }
  NSString *order = FFRefuseOrder(wanted, journal, bundled);
  if (order != nil) {
    NSString *problem = [NSString stringWithFormat:@"Nothing was installed: %@.", order];
    FFSay(@"%@", problem);
    FFFinishPatches(FFVerbInstall, problem, @[ problem ]);
    return 1;
  }
  if (!FFMakeSystemVolumeWritable()) {
    NSString *problem = @"The system volume is read-only on this start and could not be made "
                        @"writable, so no upgrade can be installed. Restart the device and try "
                        @"again.";
    FFSay(@"%@", problem);
    FFFinishPatches(FFVerbInstall, problem, @[ problem ]);
    return 1;
  }
  [[NSFileManager defaultManager] createDirectoryAtPath:FFPatchedFolder
                            withIntermediateDirectories:YES
                                             attributes:@{NSFilePosixPermissions : @(FFFolderMode)}
                                                  error:NULL];
  NSDate *started = [NSDate date];
  NSMutableArray<NSString *> *problems = [NSMutableArray new];
  NSMutableArray<NSString *> *installed = [NSMutableArray new];
  FFSay(@"Installing %@, one at a time.", FFUpgrades(wanted.count));
  for (FFPatch *patch in wanted) {
    FFTickPatches(FFVerbInstall, installed.count, wanted.count, patch.title, started);
    FFSay(@"Installing %@.", patch.name);
    NSString *problem = FFInstallOne(patch);
    if (problem != nil) {
      NSMutableArray<NSString *> *left = [NSMutableArray new];
      NSUInteger back = FFUndoPatch(patch.identifier, @"because it could not be installed", left);
      NSString *line =
        [NSString stringWithFormat:@"%@ was not installed: %@.%@", patch.name, problem,
                                   back > 0 ? @" What it had changed was put back." : @""];
      FFSay(@"%@", line);
      [problems addObject:line];
      [problems addObjectsFromArray:left];
      break;
    }
    [installed addObject:patch.name];
    FFSay(@"Installed %@.", patch.name);
  }
  NSString *result =
    problems.count == 0
      ? [NSString stringWithFormat:@"Installed %@.", [installed componentsJoinedByString:@", "]]
      : [NSString stringWithFormat:@"Installed %lu of %@.", (unsigned long)installed.count,
                                   FFUpgrades(wanted.count)];
  FFFinishPatches(FFVerbInstall, result, problems);
  return problems.count > 0 ? 1 : 0;
}

static NSSet<NSString *> *FFPathsOfRecord(NSDictionary *record) {
  NSMutableSet<NSString *> *paths = [NSMutableSet new];
  for (NSDictionary *entry in record[@"files"]) {
    if ([entry isKindOfClass:[NSDictionary class]] &&
        [entry[@"path"] isKindOfClass:[NSString class]]) {
      [paths addObject:entry[@"path"]];
    }
  }
  return paths;
}

static NSString *FFRefuseUndo(NSArray<NSString *> *wanted, NSDictionary *journal) {
  for (FFPatch *patch in FFBundledPatches()) {
    if ([wanted containsObject:patch.identifier] ||
        FFPatchRecord(journal, patch.identifier) == nil) {
      continue;
    }
    for (NSString *need in patch.needs) {
      if ([wanted containsObject:need]) {
        return [NSString stringWithFormat:@"%@ is installed and needs %@; put both back, or "
                                          @"everything",
                                          patch.name, need];
      }
    }
  }
  NSArray *records = journal[@"patches"];
  for (NSUInteger index = 0; index < records.count; index++) {
    NSDictionary *record = records[index];
    if (record[@"undone"] != nil || ![wanted containsObject:record[@"id"]]) {
      continue;
    }
    NSSet<NSString *> *paths = FFPathsOfRecord(record);
    for (NSUInteger later = index + 1; later < records.count; later++) {
      NSDictionary *other = records[later];
      if (other[@"undone"] != nil || [wanted containsObject:other[@"id"]]) {
        continue;
      }
      NSMutableSet<NSString *> *shared = [paths mutableCopy];
      [shared intersectSet:FFPathsOfRecord(other)];
      if (shared.count > 0) {
        return [NSString stringWithFormat:@"%@ %@ changed %@ after %@ %@ did; put both back, "
                                          @"or everything",
                                          other[@"title"], other[@"version"], shared.anyObject,
                                          record[@"title"], record[@"version"]];
      }
    }
  }
  return nil;
}

int FFUndoPatches(NSArray<NSString *> *words) {
  NSDictionary *journal = FFReadPatchJournal();
  NSMutableArray<NSString *> *wanted = [NSMutableArray new];
  for (NSDictionary *record in [journal[@"patches"] reverseObjectEnumerator]) {
    NSString *identifier = record[@"id"];
    if (record[@"undone"] == nil && ![wanted containsObject:identifier] &&
        (words.count == 0 || [words containsObject:identifier])) {
      [wanted addObject:identifier];
    }
  }
  if (wanted.count == 0) {
    NSString *result = @"No upgrade is installed that could be put back.";
    FFSay(@"%@", result);
    FFFinishPatches(FFVerbUndo, result, @[]);
    return 0;
  }
  NSString *refused = FFRefuseUndo(wanted, journal);
  if (refused != nil) {
    NSString *problem = [NSString stringWithFormat:@"Nothing was put back: %@.", refused];
    FFSay(@"%@", problem);
    FFFinishPatches(FFVerbUndo, problem, @[ problem ]);
    return 1;
  }
  if (!FFMakeSystemVolumeWritable()) {
    NSString *problem = @"The system volume is read-only on this start and could not be made "
                        @"writable, so no upgrade can be put back. Restart the device and try "
                        @"again.";
    FFSay(@"%@", problem);
    FFFinishPatches(FFVerbUndo, problem, @[ problem ]);
    return 1;
  }
  NSDate *started = [NSDate date];
  NSMutableArray<NSString *> *problems = [NSMutableArray new];
  NSUInteger done = 0;
  for (NSString *identifier in wanted) {
    FFTickPatches(FFVerbUndo, done, wanted.count, identifier, started);
    FFUndoPatch(identifier, @"because it was asked for", problems);
    done++;
  }
  NSString *result = [NSString
    stringWithFormat:@"Put back what %@ had replaced.", FFUpgrades(wanted.count)];
  FFFinishPatches(FFVerbUndo, result, problems);
  return problems.count > 0 ? 1 : 0;
}

void FFSettleUnfinishedPatches(void) {
  NSMutableArray<NSString *> *unfinished = [NSMutableArray new];
  for (NSDictionary *record in FFReadPatchJournal()[@"patches"]) {
    if (record[@"undone"] == nil && record[@"at"] == nil) {
      [unfinished addObject:record[@"id"]];
    }
  }
  if (unfinished.count == 0 || !FFMakeSystemVolumeWritable()) {
    return;
  }
  NSMutableArray<NSString *> *problems = [NSMutableArray new];
  for (NSString *identifier in unfinished.reverseObjectEnumerator) {
    FFUndoPatch(identifier, @"because installing it was cut short", problems);
  }
  for (NSString *problem in problems) {
    FFSay(@"%@", problem);
  }
}

static NSArray<NSMutableDictionary *> *FFTrialRecords(NSDictionary *journal) {
  NSDate *boot = FFBootTime();
  NSMutableArray<NSMutableDictionary *> *waiting = [NSMutableArray new];
  for (NSMutableDictionary *record in journal[@"patches"]) {
    NSDate *made = record[@"at"];
    if (record[@"undone"] == nil && record[@"survived"] == nil && boot != nil &&
        [made isKindOfClass:[NSDate class]] && [made compare:boot] == NSOrderedAscending) {
      [waiting addObject:record];
    }
  }
  return waiting;
}

BOOL FFPatchesAreOnTrial(void) {
  return FFTrialRecords(FFReadPatchJournal()).count > 0;
}

NSDictionary *FFPatchTrialReach(void) {
  return FFTrialRecords(FFReadPatchJournal()).firstObject[@"reach"];
}

NSString *FFPatchTrialNames(void) {
  NSMutableArray<NSString *> *names = [NSMutableArray new];
  for (NSDictionary *record in FFTrialRecords(FFReadPatchJournal())) {
    [names addObject:[NSString stringWithFormat:@"%@ %@", record[@"title"], record[@"version"]]];
  }
  return [names componentsJoinedByString:@", "];
}

NSString *FFPatchTrialProblem(void) {
  NSArray<FFPatch *> *bundled = FFBundledPatches();
  for (NSDictionary *record in FFTrialRecords(FFReadPatchJournal())) {
    for (FFPatch *patch in bundled) {
      if (![patch.identifier isEqual:record[@"id"]] ||
          ![patch.version isEqual:record[@"version"]]) {
        continue;
      }
      NSString *problem = FFFailedCheck(patch);
      if (problem != nil) {
        return [NSString stringWithFormat:@"%@ failed %@", patch.name, problem];
      }
    }
  }
  return nil;
}

void FFMarkPatchesSurvived(void) {
  NSMutableDictionary *journal = FFPatchJournal();
  NSArray<NSMutableDictionary *> *waiting = FFTrialRecords(journal);
  for (NSMutableDictionary *record in waiting) {
    record[@"survived"] = [NSDate date];
  }
  if (waiting.count > 0) {
    FFWritePatchJournal(journal);
  }
}

NSUInteger FFUndoPatchesOnTrial(NSString *why, NSMutableArray<NSString *> *problems) {
  NSMutableArray<NSString *> *waiting = [NSMutableArray new];
  for (NSDictionary *record in FFTrialRecords(FFReadPatchJournal())) {
    [waiting addObject:record[@"id"]];
  }
  NSUInteger back = 0;
  if (waiting.count > 0 && FFMakeSystemVolumeWritable()) {
    for (NSString *identifier in waiting.reverseObjectEnumerator) {
      back += FFUndoPatch(identifier, why, problems);
    }
  }
  return back;
}

static void FFPrintPatches(void) {
  NSArray<FFPatch *> *bundled = FFBundledPatches();
  NSDictionary *journal = FFReadPatchJournal();
  printf("Upgrades that came with this version of Fleet Finch: %lu\n",
         (unsigned long)bundled.count);
  for (FFPatch *patch in bundled) {
    NSDictionary *record = FFPatchRecord(journal, patch.identifier);
    NSString *state = @"not installed";
    if (FFPatchIsInstalled(journal, patch)) {
      state = [NSString
        stringWithFormat:@"installed %@, %@", FFFormatDay(record[@"at"]),
                         record[@"survived"] != nil ? @"and through a restart since"
                                                    : @"not through a restart yet"];
    } else if (record[@"at"] != nil) {
      state = [NSString stringWithFormat:@"version %@ is installed", record[@"version"]];
    }
    NSString *files = FFCounted(patch.files.count, @"file", @"files");
    NSString *links = patch.links.count > 0
                        ? [@" and " stringByAppendingString:FFCounted(patch.links.count, @"link",
                                                                       @"links")]
                        : @"";
    printf("  %-20s %s, %s%s: %s\n", patch.identifier.UTF8String, patch.name.UTF8String,
           files.UTF8String, links.UTF8String, state.UTF8String);
  }
}

static int FFCheckPatches(void) {
  NSDictionary *journal = FFReadPatchJournal();
  int result = 0;
  for (FFPatch *patch in FFBundledPatches()) {
    if (!FFPatchIsInstalled(journal, patch)) {
      printf("%s: not installed\n", patch.name.UTF8String);
      continue;
    }
    NSUInteger changed = 0;
    for (FFPatchFile *file in patch.files) {
      if (!FFIsInPlace(file)) {
        printf("%s: %s is not the file the upgrade put there\n", patch.name.UTF8String,
               file.path.UTF8String);
        changed++;
      }
    }
    for (FFPatchLink *link in patch.links) {
      if (!FFLinkIsInPlace(link)) {
        printf("%s: %s is not the link the upgrade made\n", patch.name.UTF8String,
               link.path.UTF8String);
        changed++;
      }
    }
    for (NSString *path in patch.removes) {
      if (!FFIsGone(path)) {
        printf("%s: %s, which the upgrade took away, is back\n", patch.name.UTF8String,
               path.UTF8String);
        changed++;
      }
    }
    NSString *failed = FFFailedCheck(patch);
    if (failed != nil) {
      printf("%s: %s\n", patch.name.UTF8String, failed.UTF8String);
      changed++;
    }
    if (changed == 0) {
      NSUInteger placed = patch.files.count + patch.links.count;
      NSString *which =
        placed == 1 ? @"its one file is"
                    : [NSString stringWithFormat:@"all %lu files are", (unsigned long)placed];
      printf("%s: %s in place and its checks pass\n", patch.name.UTF8String, which.UTF8String);
    }
    result = changed > 0 ? 1 : result;
  }
  return result;
}

static int FFLoadOne(NSArray<NSString *> *words) {
  if (words.count != 3) {
    fprintf(stderr, "fleetfinch: patches loads LIBRARY SYMBOL call|variable|exists\n");
    return 2;
  }
  void *library = dlopen(words[0].fileSystemRepresentation, RTLD_NOW | RTLD_LOCAL);
  if (library == NULL) {
    printf("%s\n", dlerror());
    return 1;
  }
  void *symbol = dlsym(library, words[1].UTF8String);
  if (symbol == NULL) {
    printf("%s has no %s\n", words[0].UTF8String, words[1].UTF8String);
    return 1;
  }
  if ([words[2] isEqualToString:FFLoadsExists]) {
    printf("%s has %s\n", words[0].UTF8String, words[1].UTF8String);
    return 0;
  }
  const char *text = NULL;
  if ([words[2] isEqualToString:FFLoadsVariable]) {
    text = *(const char *const *)symbol;
  } else {
    text = ((const char *(*)(int))symbol)(0);
  }
  printf("%s\n", text != NULL ? text : "(nothing)");
  return 0;
}

int FFPatchesCommand(NSArray<NSString *> *arguments) {
  NSString *verb = arguments.firstObject ?: @"status";
  NSArray<NSString *> *words =
    arguments.count > 1 ? [arguments subarrayWithRange:NSMakeRange(1, arguments.count - 1)] : @[];
  if ([verb isEqualToString:@"status"]) {
    FFPrintPatches();
    return 0;
  }
  if ([verb isEqualToString:@"check"]) {
    return FFCheckPatches();
  }
  if ([verb isEqualToString:FFLoadsVerb]) {
    return FFLoadOne(words);
  }
  BOOL installing = [verb isEqualToString:FFVerbInstall];
  if (!installing && ![verb isEqualToString:FFVerbUndo]) {
    fprintf(stderr, "fleetfinch: patches does not know how to %s\n", verb.UTF8String);
    return 1;
  }
  if (getuid() != 0) {
    fprintf(stderr, "fleetfinch: only root may %s an upgrade\n", verb.UTF8String);
    return 1;
  }
  NSArray<NSString *> *known = [FFBundledPatches() valueForKey:@"identifier"];
  for (NSString *word in words) {
    if (![known containsObject:word]) {
      fprintf(stderr, "fleetfinch: no upgrade called %s came with this version; "
                      "fleetfinch patches status lists them\n",
              word.UTF8String);
      return 1;
    }
  }
  return FFHandOver(FFListPatches, verb, words, ^int {
    return installing ? FFInstallPatches(words) : FFUndoPatches(words);
  });
}
