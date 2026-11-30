#import "FFCleanup.h"

#import <notify.h>
#import <sys/mount.h>
#import <sys/stat.h>
#import <sys/sysctl.h>
#import <time.h>

NSString *const FFManifestPath = @"/Applications/FleetFinch.app/Cleanup.plist";
NSString *const FFCydiaManifestPath = @"/Applications/FleetFinch.app/Cydia.plist";
NSString *const FFLiftPath = @"/private/var/FleetFinch/lifted.plist";
NSString *const FFListStock = @"stock";
NSString *const FFListCydia = @"cydia";
NSString *const FFStateFolder = @"/private/var/FleetFinch";
NSString *const FFRemovedFolder = @"/private/var/FleetFinch/Removed";
NSString *const FFBatchFolder = @"/private/var/FleetFinch/Batches";
NSString *const FFRemovedRecordPath = @"/private/var/FleetFinch/removed.plist";
NSString *const FFJournalPath = @"/private/var/FleetFinch/cleanup.plist";
NSString *const FFProgressPath = @"/private/var/FleetFinch/progress.plist";
NSString *const FFLogPath = @"/private/var/FleetFinch/cleanup.log";
NSString *const FFRequestFolder = @"/private/var/mobile/Library/FleetFinch/Requests";
NSString *const FFCleanupChanged = @"com.fleetfinch.app.cleanup.changed";
NSString *const FFVerbRemove = @"remove";
NSString *const FFVerbRestore = @"restore";

static const uint64_t FFBlockBytes = 512;
static const CFAbsoluteTime FFRecordFreshFor = 0.5;

@implementation FFCleanupGroup

@end

@implementation FFLiftedComponent

@end

@implementation FFCleanupCount

- (void)add:(FFCleanupCount *)other {
  self.present += other.present;
  self.removed += other.removed;
  self.absent += other.absent;
  self.presentBytes += other.presentBytes;
  self.removedBytes += other.removedBytes;
}

@end

static NSDictionary *FFReadManifest(NSString *file) {
  NSDictionary *manifest = [NSDictionary dictionaryWithContentsOfFile:file];
  return [manifest isKindOfClass:[NSDictionary class]] ? manifest : @{};
}

static NSDictionary *FFManifest(NSString *list) {
  static NSDictionary *stock;
  static NSDictionary *cydia;
  static dispatch_once_t once;
  dispatch_once(&once, ^{
    stock = FFReadManifest(FFManifestPath);
    cydia = FFReadManifest(FFCydiaManifestPath);
  });
  return [list isEqualToString:FFListCydia] ? cydia : stock;
}

static NSArray<NSString *> *FFPathsIn(id listed) {
  NSMutableArray<NSString *> *kept = [NSMutableArray new];
  NSMutableSet<NSString *> *seen = [NSMutableSet new];
  for (NSString *path in [listed isKindOfClass:[NSArray class]] ? listed : @[]) {
    if ([path isKindOfClass:[NSString class]] && [path hasPrefix:@"/"] &&
        ![seen containsObject:path]) {
      [kept addObject:path];
      [seen addObject:path];
    }
  }
  return kept;
}

static NSArray<NSString *> *FFWordsIn(id listed) {
  NSMutableArray<NSString *> *words = [NSMutableArray new];
  for (NSString *word in [listed isKindOfClass:[NSArray class]] ? listed : @[]) {
    if ([word isKindOfClass:[NSString class]] && word.length > 0) {
      [words addObject:word];
    }
  }
  return words;
}

static NSArray<FFCleanupGroup *> *FFReadGroups(NSString *list) {
  NSMutableArray<FFCleanupGroup *> *groups = [NSMutableArray new];
  NSArray *listed = FFManifest(list)[@"groups"];
  for (NSDictionary *each in [listed isKindOfClass:[NSArray class]] ? listed : @[]) {
    if (![each isKindOfClass:[NSDictionary class]] ||
        ![each[@"paths"] isKindOfClass:[NSArray class]] ||
        ![each[@"id"] isKindOfClass:[NSString class]]) {
      continue;
    }
    NSArray *models = each[@"models"];
    if ([models isKindOfClass:[NSArray class]] && ![models containsObject:FFDeviceModel()]) {
      continue;
    }
    FFCleanupGroup *group = [FFCleanupGroup new];
    group.identifier = each[@"id"];
    group.title = [each[@"title"] isKindOfClass:[NSString class]] ? each[@"title"] : each[@"id"];
    group.paths = FFPathsIn(each[@"paths"]);
    group.list = list;
    NSNumber *discard = each[@"discard"];
    group.discard = [discard isKindOfClass:[NSNumber class]] && discard.boolValue;
    [groups addObject:group];
  }
  return groups;
}

NSArray<FFCleanupGroup *> *FFGroupsOfList(NSString *list) {
  static NSArray<FFCleanupGroup *> *stock;
  static NSArray<FFCleanupGroup *> *cydia;
  static dispatch_once_t once;
  dispatch_once(&once, ^{
    stock = FFReadGroups(FFListStock);
    cydia = FFReadGroups(FFListCydia);
  });
  return [list isEqualToString:FFListCydia] ? cydia : stock;
}

NSArray<FFCleanupGroup *> *FFCleanupGroups(void) {
  return FFGroupsOfList(FFListStock);
}

NSArray<FFLiftedComponent *> *FFLiftedComponents(void) {
  static NSArray<FFLiftedComponent *> *components;
  static dispatch_once_t once;
  dispatch_once(&once, ^{
    NSMutableArray<FFLiftedComponent *> *read = [NSMutableArray new];
    NSArray *listed = FFManifest(FFListCydia)[@"lifted"];
    for (NSDictionary *each in [listed isKindOfClass:[NSArray class]] ? listed : @[]) {
      if (![each isKindOfClass:[NSDictionary class]] ||
          ![each[@"id"] isKindOfClass:[NSString class]]) {
        continue;
      }
      FFLiftedComponent *component = [FFLiftedComponent new];
      component.identifier = each[@"id"];
      component.title =
        [each[@"title"] isKindOfClass:[NSString class]] ? each[@"title"] : each[@"id"];
      component.packages = FFWordsIn(each[@"packages"]);
      component.paths = FFPathsIn(each[@"paths"]);
      component.changing = FFPathsIn(each[@"changing"]);
      [read addObject:component];
    }
    components = read;
  });
  return components;
}

NSDictionary *FFCydiaRecords(void) {
  NSDictionary *records = FFManifest(FFListCydia)[@"records"];
  NSString *device = [records isKindOfClass:[NSDictionary class]] ? records[@"device"] : nil;
  if (![records isKindOfClass:[NSDictionary class]]) {
    return @{};
  }
  return @{
    @"cydia" : FFWordsIn(records[@"cydia"]),
    @"empty" : FFWordsIn(records[@"empty"]),
    @"prefixes" : FFWordsIn(records[@"prefixes"]),
    @"device" : [device isKindOfClass:[NSString class]] ? device : @"",
  };
}

NSDictionary *FFReadLift(void) {
  NSDictionary *lift = [NSDictionary dictionaryWithContentsOfFile:FFLiftPath];
  return [lift isKindOfClass:[NSDictionary class]] ? lift : @{};
}

NSString *FFKeptPath(NSString *path) {
  return [FFRemovedFolder stringByAppendingString:path];
}

NSDictionary<NSString *, NSNumber *> *FFReadRemoved(void) {
  static NSDictionary<NSString *, NSNumber *> *record;
  static struct timespec changed;
  static off_t length;
  static CFAbsoluteTime looked;
  static NSObject *guard;
  static dispatch_once_t once;
  dispatch_once(&once, ^{
    guard = [NSObject new];
  });
  @synchronized(guard) {
    CFAbsoluteTime now = CFAbsoluteTimeGetCurrent();
    if (record != nil && now >= looked && now - looked < FFRecordFreshFor) {
      return record;
    }
    looked = now;
    struct stat info;
    if (stat(FFRemovedRecordPath.fileSystemRepresentation, &info) != 0) {
      record = @{};
      length = -1;
      return record;
    }
    if (record == nil || info.st_size != length || info.st_mtimespec.tv_sec != changed.tv_sec ||
        info.st_mtimespec.tv_nsec != changed.tv_nsec) {
      NSDictionary *read = [NSDictionary dictionaryWithContentsOfFile:FFRemovedRecordPath];
      record = [read isKindOfClass:[NSDictionary class]] ? read : @{};
      changed = info.st_mtimespec;
      length = info.st_size;
    }
    return record;
  }
}

FFItemState FFStateOfPath(NSString *path) {
  struct stat info;
  if (lstat(path.fileSystemRepresentation, &info) == 0) {
    return FFItemPresent;
  }
  if (lstat(FFKeptPath(path).fileSystemRepresentation, &info) == 0) {
    return FFItemRemoved;
  }
  return FFReadRemoved()[path] != nil ? FFItemRemoved : FFItemAbsent;
}

uint64_t FFSpaceTaken(NSString *path, NSUInteger *entries, uint64_t *length) {
  struct stat info;
  if (lstat(path.fileSystemRepresentation, &info) != 0) {
    return 0;
  }
  uint64_t space = (uint64_t)info.st_blocks * FFBlockBytes;
  if (entries != NULL) {
    *entries += 1;
  }
  if (length != NULL && S_ISREG(info.st_mode)) {
    *length += (uint64_t)info.st_size;
  }
  if (!S_ISDIR(info.st_mode)) {
    return space;
  }
  NSFileManager *manager = [NSFileManager defaultManager];
  for (NSString *name in [manager contentsOfDirectoryAtPath:path error:NULL]) {
    @autoreleasepool {
      space += FFSpaceTaken([path stringByAppendingPathComponent:name], entries, length);
    }
  }
  return space;
}

uint64_t FFSizeOfRemoved(NSString *path) {
  NSString *kept = FFKeptPath(path);
  struct stat info;
  if (lstat(kept.fileSystemRepresentation, &info) == 0) {
    return FFSpaceTaken(kept, NULL, NULL);
  }
  NSNumber *recorded = FFReadRemoved()[path];
  return [recorded isKindOfClass:[NSNumber class]] ? recorded.unsignedLongLongValue : 0;
}

FFCleanupCount *FFCountGroup(FFCleanupGroup *group, BOOL measure) {
  FFCleanupCount *count = [FFCleanupCount new];
  for (NSString *path in group.paths) {
    switch (FFStateOfPath(path)) {
      case FFItemPresent:
        count.present += 1;
        count.presentBytes += measure ? FFSpaceTaken(path, NULL, NULL) : 0;
        break;
      case FFItemRemoved:
        count.removed += 1;
        count.removedBytes += measure ? FFSizeOfRemoved(path) : 0;
        break;
      case FFItemAbsent:
        count.absent += 1;
        break;
    }
  }
  return count;
}

NSDictionary *FFReadJournal(void) {
  NSDictionary *journal = [NSDictionary dictionaryWithContentsOfFile:FFJournalPath];
  return [journal isKindOfClass:[NSDictionary class]] ? journal : @{};
}

NSDictionary *FFReadProgress(void) {
  NSDictionary *progress = [NSDictionary dictionaryWithContentsOfFile:FFProgressPath];
  return [progress isKindOfClass:[NSDictionary class]] ? progress : @{};
}

NSString *FFSendRequest(NSString *list, NSString *verb, NSArray<NSString *> *groups) {
  NSFileManager *manager = [NSFileManager defaultManager];
  [manager createDirectoryAtPath:FFRequestFolder
     withIntermediateDirectories:YES
                      attributes:nil
                           error:NULL];
  NSString *name = [[NSUUID UUID].UUIDString stringByAppendingPathExtension:@"plist"];
  NSString *file = [FFRequestFolder stringByAppendingPathComponent:name];
  NSDictionary *request =
    @{@"list" : list, @"verb" : verb, @"groups" : groups ?: @[], @"at" : [NSDate date]};
  return [request writeToFile:file atomically:YES] ? file : nil;
}

uint64_t FFRoomAt(NSString *path) {
  struct statfs volume;
  if (statfs(path.fileSystemRepresentation, &volume) != 0) {
    return 0;
  }
  return (uint64_t)volume.f_bavail * (uint64_t)volume.f_bsize;
}

NSString *FFFormatBytes(uint64_t bytes) {
  static NSString *const units[] = {@"bytes", @"KB", @"MB", @"GB", @"TB"};
  double amount = (double)bytes;
  int unit = 0;
  while (amount >= 1024.0 && unit < 4) {
    amount /= 1024.0;
    unit++;
  }
  if (unit == 0) {
    return [NSString stringWithFormat:@"%llu bytes", bytes];
  }
  return [NSString stringWithFormat:(amount >= 100.0 ? @"%.0f %@" : @"%.1f %@"), amount,
                                    units[unit]];
}

NSString *FFFormatDay(NSDate *date) {
  time_t seconds = (time_t)date.timeIntervalSince1970;
  struct tm parts;
  localtime_r(&seconds, &parts);
  char text[32];
  snprintf(text, sizeof(text), "%04d-%02d-%02d %02d:%02d", parts.tm_year + 1900,
           parts.tm_mon + 1, parts.tm_mday, parts.tm_hour, parts.tm_min);
  return @(text);
}

static NSString *FFSystemString(const char *name) {
  char value[128];
  size_t size = sizeof(value);
  if (sysctlbyname(name, value, &size, NULL, 0) != 0 || size == 0) {
    return @"";
  }
  value[sizeof(value) - 1] = '\0';
  return @(value);
}

NSString *FFDeviceModel(void) {
  return FFSystemString("hw.machine");
}

NSString *FFHardwareValue(NSString *key) {
  return FFSystemString([@"hw." stringByAppendingString:key].UTF8String);
}

NSString *FFSystemVersion(void) {
  static NSString *system;
  static dispatch_once_t once;
  dispatch_once(&once, ^{
    NSDictionary *version = [NSDictionary
      dictionaryWithContentsOfFile:@"/System/Library/CoreServices/SystemVersion.plist"];
    NSString *product = version[@"ProductVersion"];
    system = [product isKindOfClass:[NSString class]] ? [product copy] : @"";
  });
  return system;
}

NSDate *FFBootTime(void) {
  struct timeval boot;
  size_t size = sizeof(boot);
  int name[2] = {CTL_KERN, KERN_BOOTTIME};
  if (sysctl(name, 2, &boot, &size, NULL, 0) != 0 || boot.tv_sec == 0) {
    return nil;
  }
  return [NSDate dateWithTimeIntervalSince1970:(NSTimeInterval)boot.tv_sec + boot.tv_usec / 1e6];
}

BOOL FFListIsTested(NSString *list) {
  NSString *model = FFDeviceModel();
  NSString *system = FFSystemVersion();
  NSArray *tested = FFManifest(list)[@"tested"];
  for (NSDictionary *each in [tested isKindOfClass:[NSArray class]] ? tested : @[]) {
    if ([each isKindOfClass:[NSDictionary class]] && [each[@"model"] isEqual:model] &&
        [each[@"system"] isEqual:system]) {
      return YES;
    }
  }
  return NO;
}
