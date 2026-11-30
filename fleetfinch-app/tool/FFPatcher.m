#import "FFPatcher.h"

#import <CommonCrypto/CommonDigest.h>
#import <Security/Security.h>
#import <fcntl.h>
#import <signal.h>
#import <sys/stat.h>
#import <unistd.h>

#import "FFCleaner.h"
#import "FFCleanup.h"
#import "FFCopy.h"
#import "FFHealth.h"
#import "FFPatches.h"

OSStatus SecTrustGetOTAPKIAssetVersionNumber(int *versionNumber);

static NSString *const FFBackSuffix = @".ffback";
static const size_t FFChunk = 65536;
static const uint64_t FFRoomToSpare = 4 * 1024 * 1024;
static const unsigned FFEndTries = 25;
static const useconds_t FFEndEvery = 200000;
static const unsigned FFCheckTries = 20;
static const unsigned FFFolderMode = 0755;
static const unsigned FFRecordMode = 0644;

static NSString *FFFiles(NSUInteger count) {
  return [NSString stringWithFormat:@"%lu %@", (unsigned long)count,
                                    count == 1 ? @"file" : @"files"];
}

static NSString *FFUpgrades(NSUInteger count) {
  return [NSString stringWithFormat:@"%lu %@", (unsigned long)count,
                                    count == 1 ? @"upgrade" : @"upgrades"];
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
  return [FFDigestOfFile(file.path) isEqualToString:file.digest];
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
  int to = open(part.fileSystemRepresentation, O_WRONLY | O_CREAT | O_EXCL, file.mode);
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
  whole = whole && got == 0 && fchmod(to, (mode_t)file.mode) == 0 && fchown(to, 0, 0) == 0 &&
          fsync(to) == 0;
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

static NSString *FFFailedCheck(FFPatch *patch) {
  for (NSDictionary *check in patch.checks) {
    NSString *kind = [check[@"kind"] description];
    if (![kind isEqualToString:FFCheckTrustStore]) {
      return [NSString stringWithFormat:@"this version of Fleet Finch does not know its check "
                                        @"“%@”",
                                        kind];
    }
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

static NSString *FFInstallOne(FFPatch *patch) {
  NSFileManager *manager = [NSFileManager defaultManager];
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
  NSMutableDictionary *record = FFOpenRecord(journal, patch.identifier);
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
    if (FFEntryOf(record, file.path) == nil) {
      struct stat info;
      BOOL had = lstat(file.path.fileSystemRepresentation, &info) == 0;
      if (had && !S_ISREG(info.st_mode)) {
        return [NSString stringWithFormat:@"%@ is not a plain file", file.path];
      }
      NSString *problem = nil;
      if (had) {
        NSString *kept = FFKeptCopy(patch.identifier, patch.version, file.path);
        [manager removeItemAtPath:kept error:NULL];
        problem = FFCopyTree(file.path, kept);
      } else {
        problem = FFMakeFolders(file.path.stringByDeletingLastPathComponent, record[@"made"]);
      }
      if (problem != nil) {
        return problem;
      }
      [record[@"files"] addObject:[@{@"path" : file.path, @"had" : @(had)} mutableCopy]];
      if (!FFWritePatchJournal(journal)) {
        return @"its record could not be written";
      }
    }
    if (!FFIsInPlace(file)) {
      NSString *problem = FFPlace(file);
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
  record[@"at"] = [NSDate date];
  return FFWritePatchJournal(journal) ? nil : @"its record could not be written";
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
      if (unlink(path.fileSystemRepresentation) == 0 || errno == ENOENT) {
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
  FFSay(@"Put back %@ of %@ %@ %@.", FFFiles(back), record[@"title"], record[@"version"], why);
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

int FFInstallPatches(NSArray<NSString *> *words) {
  NSDictionary *journal = FFReadPatchJournal();
  NSMutableArray<FFPatch *> *wanted = [NSMutableArray new];
  for (FFPatch *patch in FFBundledPatches()) {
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

int FFUndoPatches(NSArray<NSString *> *words) {
  NSMutableArray<NSString *> *wanted = [NSMutableArray new];
  for (NSDictionary *record in [FFReadPatchJournal()[@"patches"] reverseObjectEnumerator]) {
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
    printf("  %-20s %s, %lu files: %s\n", patch.identifier.UTF8String, patch.name.UTF8String,
           (unsigned long)patch.files.count, state.UTF8String);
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
    for (NSDictionary *check in patch.checks) {
      if ([check[@"kind"] isEqual:FFCheckTrustStore]) {
        int found = FFLoadedTrustStore();
        BOOL right = found == [check[@"version"] intValue];
        printf("%s: iOS has loaded the certificates it trusts as version %d%s\n",
               patch.name.UTF8String, found, right ? "" : ", which is not this upgrade's");
        changed += right ? 0 : 1;
      }
    }
    if (changed == 0) {
      printf("%s: all %lu files are in place\n", patch.name.UTF8String,
             (unsigned long)patch.files.count);
    }
    result = changed > 0 ? 1 : result;
  }
  return result;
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
