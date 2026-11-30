#import "FFStore.h"

#import <UIKit/UIKit.h>
#import <notify.h>
#import <sys/stat.h>

NSString *const FFStoreChanged = @"com.fleetfinch.app.store.changed";

static const NSTimeInterval FFReportEvery = 0.25;
static const NSTimeInterval FFShowAfter = 0.3;
static const NSTimeInterval FFShowAtLeast = 0.6;
static const NSTimeInterval FFShowFull = 0.4;
static const NSTimeInterval FFTimerSlack = 0.02;

static NSTimeInterval FFNow(void) {
  return [NSProcessInfo processInfo].systemUptime;
}

static NSUInteger FFNumber(id value) {
  return [value isKindOfClass:[NSNumber class]] ? [value unsignedIntegerValue] : 0;
}

static BOOL FFSame(id one, id other) {
  return one == other || [one isEqual:other];
}

static NSArray<NSString *> *FFLists(void) {
  return @[ FFListStock, FFListCydia ];
}

@interface FFListStatus ()

@property(nonatomic) FFCleanupCount *total;
@property(nonatomic) BOOL measured;
@property(nonatomic) float part;
@property(nonatomic) NSUInteger age;
@property(nonatomic) NSDictionary<NSString *, FFCleanupCount *> *counts;
@property(nonatomic) NSSet<NSString *> *complete;
@property(nonatomic) NSDictionary<NSString *, NSNumber *> *states;
@property(nonatomic) NSDictionary<NSString *, NSNumber *> *sizes;

@end

@implementation FFListStatus

- (FFCleanupCount *)countOfGroup:(NSString *)identifier {
  return self.counts[identifier];
}

- (BOOL)groupIsMeasured:(NSString *)identifier {
  return [self.complete containsObject:identifier];
}

- (FFItemState)stateOfPath:(NSString *)path {
  NSNumber *state = self.states[path];
  return state != nil ? (FFItemState)state.integerValue : FFItemAbsent;
}

- (NSNumber *)sizeOfPath:(NSString *)path {
  return self.sizes[path];
}

@end

static FFListStatus *FFStatus(NSArray<FFCleanupGroup *> *groups,
                              NSDictionary<NSString *, NSNumber *> *states,
                              NSDictionary<NSString *, NSNumber *> *weights,
                              NSDictionary<NSString *, NSNumber *> *sizes) {
  FFCleanupCount *total = [FFCleanupCount new];
  NSMutableDictionary<NSString *, FFCleanupCount *> *counts = [NSMutableDictionary new];
  NSMutableSet<NSString *> *complete = [NSMutableSet new];
  NSUInteger sized = 0;
  double work = 0;
  double done = 0;
  for (FFCleanupGroup *group in groups) {
    FFCleanupCount *count = [FFCleanupCount new];
    NSUInteger known = 0;
    for (NSString *path in group.paths) {
      NSNumber *found = states[path];
      FFItemState state = found != nil ? (FFItemState)found.integerValue : FFItemAbsent;
      if (state == FFItemAbsent) {
        count.absent += 1;
        continue;
      }
      NSNumber *size = sizes[path];
      double weight = weights[path].doubleValue;
      if (state == FFItemPresent) {
        count.present += 1;
        count.presentBytes += size.unsignedLongLongValue;
      } else {
        count.removed += 1;
        count.removedBytes += size.unsignedLongLongValue;
      }
      known += size != nil ? 1 : 0;
      work += weight;
      done += size != nil ? weight : 0;
    }
    counts[group.identifier] = count;
    if (known == count.present + count.removed) {
      [complete addObject:group.identifier];
    }
    sized += known;
    [total add:count];
  }
  FFListStatus *status = [FFListStatus new];
  status.total = total;
  status.measured = sized == total.present + total.removed;
  status.part = work > 0 ? (float)(done / work) : 1;
  status.counts = counts;
  status.complete = complete;
  status.states = states;
  status.sizes = [sizes copy] ?: @{};
  return status;
}

static FFItemState FFLook(NSString *path, NSUInteger *weight) {
  struct stat info;
  FFItemState state = FFItemPresent;
  *weight = 0;
  if (lstat(path.fileSystemRepresentation, &info) != 0) {
    if (lstat(FFKeptPath(path).fileSystemRepresentation, &info) != 0) {
      if (FFReadRemoved()[path] == nil) {
        return FFItemAbsent;
      }
      *weight = 1;
      return FFItemRemoved;
    }
    state = FFItemRemoved;
  }
  *weight = S_ISDIR(info.st_mode) && info.st_nlink > 1 ? (NSUInteger)info.st_nlink - 1 : 1;
  return state;
}

static BOOL FFIsHere(NSString *path) {
  struct stat info;
  return lstat(path.fileSystemRepresentation, &info) == 0 ||
         (errno != ENOENT && errno != ENOTDIR);
}

static NSDictionary *FFLiftSummary(void) {
  static NSDictionary *summary;
  static struct timespec changed;
  static off_t length;
  struct stat info;
  if (stat(FFLiftPath.fileSystemRepresentation, &info) != 0) {
    summary = nil;
    return @{};
  }
  if (summary != nil && info.st_size == length && info.st_mtimespec.tv_sec == changed.tv_sec &&
      info.st_mtimespec.tv_nsec == changed.tv_nsec) {
    return summary;
  }
  NSDictionary *lift = FFReadLift();
  NSMutableDictionary *packages = [NSMutableDictionary new];
  NSDictionary *components = lift[@"components"];
  for (NSString *identifier in [components isKindOfClass:[NSDictionary class]] ? components : @{}) {
    NSDictionary *component = components[identifier];
    NSDictionary *listed =
      [component isKindOfClass:[NSDictionary class]] ? component[@"packages"] : nil;
    if ([listed isKindOfClass:[NSDictionary class]]) {
      packages[identifier] = listed;
    }
  }
  NSMutableDictionary *read = [NSMutableDictionary new];
  read[@"lifted"] = @(lift.count > 0);
  read[@"packages"] = packages;
  if ([lift[@"at"] isKindOfClass:[NSDate class]]) {
    read[@"at"] = lift[@"at"];
  }
  summary = read;
  changed = info.st_mtimespec;
  length = info.st_size;
  return summary;
}

@interface FFReading : NSObject

@property(nonatomic) BOOL full;
@property(nonatomic) NSDictionary *progress;
@property(nonatomic) uint64_t room;
@property(nonatomic) NSDictionary<NSString *, NSArray<FFCleanupGroup *> *> *groups;
@property(nonatomic) NSArray<FFLiftedComponent *> *components;
@property(nonatomic) NSDictionary<NSString *, NSDictionary<NSString *, NSNumber *> *> *states;
@property(nonatomic) NSDictionary<NSString *, NSDictionary<NSString *, NSNumber *> *> *weights;
@property(nonatomic) NSSet<NSString *> *tested;
@property(nonatomic) NSSet<NSString *> *waiting;
@property(nonatomic) NSSet<NSString *> *missing;
@property(nonatomic) NSDictionary *lift;
@property(nonatomic) FFDependencyList *dependencies;
@property(nonatomic) NSDictionary<NSString *, NSString *> *versions;
@property(nonatomic) NSDictionary<NSString *, NSString *> *systemVersions;
@property(nonatomic) NSString *build;
@property(nonatomic) NSArray<FFPatch *> *patches;
@property(nonatomic) NSDictionary *patchJournal;
@property(nonatomic) NSDictionary *onboarding;

@end

@implementation FFReading

@end

static FFDependencyList *FFDependencyStock(NSArray<FFLiftedComponent *> *components) {
  static FFDependencyList *list;
  static dispatch_once_t once;
  dispatch_once(&once, ^{
    list = FFReadDependencies(components);
  });
  return list;
}

static NSArray<FFPatch *> *FFPatchStock(void) {
  static NSArray<FFPatch *> *patches;
  static dispatch_once_t once;
  dispatch_once(&once, ^{
    patches = FFBundledPatches();
  });
  return patches;
}

static NSDictionary<NSString *, NSString *> *FFVersionsHere(NSDictionary *kept) {
  NSMutableDictionary<NSString *, NSString *> *versions = [NSMutableDictionary new];
  for (NSDictionary *packages in kept.allValues) {
    for (NSString *package in packages) {
      if ([packages[package] isKindOfClass:[NSString class]]) {
        versions[package] = packages[package];
      }
    }
  }
  [versions addEntriesFromDictionary:FFInstalledVersions()];
  return versions;
}

static FFReading *FFRead(BOOL whole, void (^report)(NSString *doing, float part)) {
  FFReading *reading = [FFReading new];
  reading.progress = FFReadProgress();
  reading.room = FFRoomAt(@"/");
  reading.onboarding = FFReadOnboarding();
  if (!whole && [reading.progress[@"running"] boolValue]) {
    return reading;
  }
  reading.full = YES;
  if (report != nil) {
    report(@"Reading the lists", 0);
  }
  NSMutableDictionary<NSString *, NSArray<FFCleanupGroup *> *> *groups = [NSMutableDictionary new];
  NSUInteger listed = 0;
  for (NSString *list in FFLists()) {
    groups[list] = FFGroupsOfList(list);
    for (FFCleanupGroup *group in groups[list]) {
      listed += group.paths.count;
    }
  }
  reading.groups = groups;
  reading.components = FFLiftedComponents();
  NSMutableDictionary<NSString *, NSDictionary<NSString *, NSNumber *> *> *states =
    [NSMutableDictionary new];
  NSMutableDictionary<NSString *, NSDictionary<NSString *, NSNumber *> *> *weights =
    [NSMutableDictionary new];
  NSUInteger checked = 0;
  NSTimeInterval told = 0;
  for (NSString *list in FFLists()) {
    NSMutableDictionary<NSString *, NSNumber *> *found = [NSMutableDictionary new];
    NSMutableDictionary<NSString *, NSNumber *> *heavy = [NSMutableDictionary new];
    for (FFCleanupGroup *group in groups[list]) {
      @autoreleasepool {
        for (NSString *path in group.paths) {
          NSUInteger weight = 0;
          found[path] = @(FFLook(path, &weight));
          heavy[path] = @(weight);
        }
      }
      checked += group.paths.count;
      if (report != nil && FFNow() - told >= FFReportEvery) {
        told = FFNow();
        report(@"Checking what is installed", listed > 0 ? (float)checked / (float)listed : 0);
      }
    }
    states[list] = found;
    weights[list] = heavy;
  }
  reading.states = states;
  reading.weights = weights;
  NSMutableSet<NSString *> *missing = [NSMutableSet new];
  for (FFLiftedComponent *component in reading.components) {
    for (NSString *path in component.paths) {
      if (!FFIsHere(path)) {
        [missing addObject:path];
      }
    }
  }
  reading.missing = missing;
  NSMutableSet<NSString *> *tested = [NSMutableSet new];
  NSMutableSet<NSString *> *waiting = [NSMutableSet new];
  NSArray *batches = FFReadJournal()[@"batches"];
  for (NSString *list in FFLists()) {
    if (FFListIsTested(list)) {
      [tested addObject:list];
    }
    BOOL cydia = [list isEqualToString:FFListCydia];
    for (NSDictionary *batch in [batches isKindOfClass:[NSArray class]] ? batches : @[]) {
      if ([batch isKindOfClass:[NSDictionary class]] &&
          [batch[@"list"] isEqual:FFListCydia] == cydia && batch[@"restored"] == nil &&
          batch[@"survived"] == nil) {
        [waiting addObject:list];
      }
    }
  }
  reading.tested = tested;
  reading.waiting = waiting;
  reading.lift = FFLiftSummary();
  reading.dependencies = FFDependencyStock(reading.components);
  reading.patches = FFPatchStock();
  reading.patchJournal = FFReadPatchJournal();
  NSMutableDictionary<NSString *, NSString *> *versions =
    [FFVersionsHere(reading.lift[@"packages"]) mutableCopy];
  [versions addEntriesFromDictionary:FFPatchedVersions(reading.patches, reading.patchJournal)];
  reading.versions = versions;
  reading.build = FFSystemBuild();
  reading.systemVersions =
    FFSystemVersions(reading.dependencies, reading.build, reading.versions);
  return reading;
}

@interface FFLedger : NSObject

- (NSDictionary<NSString *, FFListStatus *> *)take:(FFReading *)reading
                                 forgettingPresent:(BOOL)present;
- (FFListStatus *)add:(NSDictionary<NSString *, NSNumber *> *)sizes
               toList:(NSString *)list
                  age:(NSUInteger)age;

@end

@implementation FFLedger {
  NSDictionary<NSString *, NSArray<FFCleanupGroup *> *> *_groups;
  NSMutableDictionary<NSString *, NSDictionary<NSString *, NSNumber *> *> *_states;
  NSMutableDictionary<NSString *, NSDictionary<NSString *, NSNumber *> *> *_weights;
  NSMutableDictionary<NSString *, NSMutableDictionary<NSString *, NSNumber *> *> *_sizes;
  NSMutableDictionary<NSString *, NSNumber *> *_ages;
  NSDate *_finished;
}

- (instancetype)init {
  self = [super init];
  if (self) {
    _states = [NSMutableDictionary new];
    _weights = [NSMutableDictionary new];
    _sizes = [NSMutableDictionary new];
    _ages = [NSMutableDictionary new];
  }
  return self;
}

- (FFListStatus *)statusOfList:(NSString *)list {
  FFListStatus *status = FFStatus(_groups[list], _states[list], _weights[list], _sizes[list]);
  status.age = _ages[list].unsignedIntegerValue;
  return status;
}

- (NSDictionary<NSString *, FFListStatus *> *)take:(FFReading *)reading
                                 forgettingPresent:(BOOL)present {
  NSMutableDictionary<NSString *, FFListStatus *> *changed = [NSMutableDictionary new];
  NSDate *finished = reading.progress[@"finished"];
  BOOL ran = NO;
  if ([finished isKindOfClass:[NSDate class]]) {
    ran = _states.count > 0 && ![finished isEqual:_finished];
    _finished = finished;
  }
  if (!reading.full) {
    return changed;
  }
  _groups = reading.groups;
  for (NSString *list in reading.states) {
    NSDictionary<NSString *, NSNumber *> *old = _states[list];
    NSDictionary<NSString *, NSNumber *> *found = reading.states[list];
    NSMutableDictionary<NSString *, NSNumber *> *sizes = _sizes[list];
    if (sizes == nil) {
      sizes = [NSMutableDictionary new];
      _sizes[list] = sizes;
    }
    NSUInteger had = sizes.count;
    if (ran) {
      [sizes removeAllObjects];
    }
    for (NSString *path in sizes.allKeys) {
      BOOL here = found[path] != nil && found[path].integerValue == FFItemPresent;
      if (!FFSame(found[path], old[path]) || (present && here)) {
        [sizes removeObjectForKey:path];
      }
    }
    if ([found isEqual:old] && sizes.count == had) {
      continue;
    }
    _states[list] = found;
    _weights[list] = reading.weights[list];
    _ages[list] = @(_ages[list].unsignedIntegerValue + 1);
    changed[list] = [self statusOfList:list];
  }
  return changed;
}

- (FFListStatus *)add:(NSDictionary<NSString *, NSNumber *> *)sizes
               toList:(NSString *)list
                  age:(NSUInteger)age {
  if (sizes.count == 0 || _ages[list].unsignedIntegerValue != age) {
    return nil;
  }
  [_sizes[list] addEntriesFromDictionary:sizes];
  return [self statusOfList:list];
}

@end

@interface FFMeasuring : NSObject

@property(nonatomic, copy) NSString *list;
@property(nonatomic, copy) NSString *first;
@property(nonatomic, copy) NSArray<FFCleanupGroup *> *order;
@property(atomic) BOOL stopped;

@end

@implementation FFMeasuring

@end

@implementation FFStore {
  dispatch_queue_t _merging;
  dispatch_queue_t _measuring;
  FFLedger *_ledger;
  NSDictionary<NSString *, NSArray<FFCleanupGroup *> *> *_groups;
  NSMutableDictionary<NSString *, FFListStatus *> *_status;
  NSSet<NSString *> *_tested;
  NSSet<NSString *> *_waiting;
  NSSet<NSString *> *_missing;
  NSDictionary *_packages;
  NSDictionary<NSString *, NSString *> *_versions;
  NSDictionary<NSString *, NSString *> *_systemVersions;
  NSDictionary *_patchJournal;
  FFMeasuring *_job;
  NSString *_wantedList;
  NSString *_wantedGroup;
  NSString *_reported;
  float _reportedPart;
  NSTimeInterval _busySince;
  NSTimeInterval _shownSince;
  NSTimeInterval _endedAt;
  BOOL _checking;
  BOOL _again;
  BOOL _forget;
  int _token;
}

+ (instancetype)shared {
  static FFStore *store;
  static dispatch_once_t once;
  dispatch_once(&once, ^{
    store = [FFStore new];
  });
  return store;
}

- (instancetype)init {
  self = [super init];
  if (self) {
    _merging = dispatch_queue_create(
      "com.fleetfinch.app.store.merging",
      dispatch_queue_attr_make_with_qos_class(DISPATCH_QUEUE_SERIAL, QOS_CLASS_USER_INITIATED, 0));
    _measuring = dispatch_queue_create(
      "com.fleetfinch.app.store.measuring",
      dispatch_queue_attr_make_with_qos_class(DISPATCH_QUEUE_SERIAL, QOS_CLASS_UTILITY, 0));
    _ledger = [FFLedger new];
    _status = [NSMutableDictionary new];
    _progress = @{};
    _token = NOTIFY_TOKEN_INVALID;
    notify_register_dispatch(FFCleanupChanged.UTF8String, &_token, dispatch_get_main_queue(),
                             ^(int token) {
                               [self refresh];
                             });
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(cameBack)
                                                 name:UIApplicationWillEnterForegroundNotification
                                               object:nil];
  }
  return self;
}

- (NSArray<FFCleanupGroup *> *)groupsOfList:(NSString *)list {
  return _groups[list];
}

- (FFListStatus *)statusOfList:(NSString *)list {
  return _status[list];
}

- (BOOL)listIsTested:(NSString *)list {
  return _tested == nil || [_tested containsObject:list];
}

- (BOOL)listAwaitsRestart:(NSString *)list {
  return [_waiting containsObject:list];
}

- (BOOL)isMissing:(NSString *)path {
  return [_missing containsObject:path];
}

- (NSUInteger)missingInComponent:(FFLiftedComponent *)component {
  NSUInteger missing = 0;
  for (NSString *path in component.paths) {
    missing += [_missing containsObject:path] ? 1 : 0;
  }
  return missing;
}

- (NSDictionary<NSString *, NSString *> *)packagesOfComponent:(NSString *)identifier {
  return _packages[identifier];
}

- (NSString *)versionOfPackage:(NSString *)identifier {
  return _versions[identifier];
}

- (NSString *)versionOfSystemItem:(NSString *)identifier {
  return _systemVersions[identifier];
}

- (BOOL)patchIsInstalled:(FFPatch *)patch {
  return FFPatchIsInstalled(_patchJournal, patch);
}

- (BOOL)patchAwaitsRestart:(FFPatch *)patch {
  return FFPatchAwaitsRestart(_patchJournal, patch);
}

- (NSArray<FFPatch *> *)pendingPatches {
  NSMutableArray<FFPatch *> *pending = [NSMutableArray new];
  for (FFPatch *patch in _patches) {
    if (!FFPatchIsInstalled(_patchJournal, patch)) {
      [pending addObject:patch];
    }
  }
  return pending;
}

- (BOOL)hasRead {
  return _groups != nil && _patches != nil;
}

- (BOOL)isOnboarded {
  FFListStatus *stock = [self statusOfList:FFListStock];
  FFListStatus *cydia = [self statusOfList:FFListCydia];
  if (![self hasRead] || stock == nil || cydia == nil) {
    return NO;
  }
  if (stock.total.present > 0 || cydia.total.present > 0 || [self pendingPatches].count > 0 ||
      [self listAwaitsRestart:FFListStock] || [self listAwaitsRestart:FFListCydia]) {
    return NO;
  }
  for (FFPatch *patch in _patches) {
    if ([self patchAwaitsRestart:patch]) {
      return NO;
    }
  }
  return YES;
}

- (void)refresh {
  if (_checking) {
    _again = YES;
    return;
  }
  _checking = YES;
  BOOL first = _status.count == 0;
  BOOL present = _forget;
  _forget = NO;
  FFLedger *ledger = _ledger;
  dispatch_queue_t merging = _merging;
  void (^report)(NSString *, float) = ^(NSString *doing, float part) {
    dispatch_async(dispatch_get_main_queue(), ^{
      self->_reported = doing;
      self->_reportedPart = part;
      [self settle:NO];
    });
  };
  dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
    FFReading *reading = FFRead(first, first ? report : nil);
    dispatch_async(merging, ^{
      NSDictionary<NSString *, FFListStatus *> *changed = [ledger take:reading
                                                     forgettingPresent:present];
      dispatch_async(dispatch_get_main_queue(), ^{
        [self takeReading:reading changed:changed];
      });
    });
  });
}

- (void)measureList:(NSString *)list first:(NSString *)group {
  _wantedList = [list copy];
  _wantedGroup = [group copy];
  [self measure];
  [self settle:NO];
}

- (void)cameBack {
  _forget = YES;
  [self refresh];
}

- (void)takeReading:(FFReading *)reading
            changed:(NSDictionary<NSString *, FFListStatus *> *)statuses {
  BOOL changed = statuses.count > 0;
  if (![_progress isEqual:reading.progress]) {
    _progress = reading.progress;
    changed = YES;
  }
  if (_room != reading.room) {
    _room = reading.room;
    changed = YES;
  }
  if (!FFSame(_onboarding, reading.onboarding)) {
    _onboarding = reading.onboarding;
    changed = YES;
  }
  if (reading.full) {
    NSDictionary *lift = reading.lift;
    BOOL lifted = [lift[@"lifted"] boolValue];
    changed = changed || _groups == nil || !FFSame(_tested, reading.tested) ||
              !FFSame(_waiting, reading.waiting) || !FFSame(_missing, reading.missing) ||
              _lifted != lifted || !FFSame(_liftedAt, lift[@"at"]) ||
              !FFSame(_packages, lift[@"packages"]) || !FFSame(_versions, reading.versions) ||
              !FFSame(_systemVersions, reading.systemVersions) ||
              !FFSame(_patchJournal, reading.patchJournal);
    _groups = reading.groups;
    _patches = reading.patches;
    _patchJournal = reading.patchJournal;
    _components = reading.components;
    _dependencies = reading.dependencies;
    _versions = reading.versions;
    _systemVersions = reading.systemVersions;
    _tested = reading.tested;
    _waiting = reading.waiting;
    _missing = reading.missing;
    _lifted = lifted;
    _liftedAt = lift[@"at"];
    _packages = lift[@"packages"];
  }
  for (NSString *list in statuses) {
    _status[list] = statuses[list];
    if ([_job.list isEqualToString:list]) {
      _job.stopped = YES;
      _job = nil;
    }
  }
  _checking = NO;
  _reported = nil;
  if (_again) {
    _again = NO;
    [self refresh];
  }
  [self measure];
  [self settle:changed];
}

- (void)measure {
  NSString *list = _wantedList;
  FFListStatus *status = list != nil ? _status[list] : nil;
  if (status == nil || status.measured || [_progress[@"running"] boolValue]) {
    return;
  }
  if (_job != nil && [_job.list isEqualToString:list] && FFSame(_job.first, _wantedGroup)) {
    return;
  }
  NSMutableArray<FFCleanupGroup *> *order = [NSMutableArray new];
  for (FFCleanupGroup *group in _groups[list]) {
    if ([group.identifier isEqual:_wantedGroup]) {
      [order insertObject:group atIndex:0];
    } else {
      [order addObject:group];
    }
  }
  _job.stopped = YES;
  FFMeasuring *job = [FFMeasuring new];
  job.list = list;
  job.first = _wantedGroup;
  job.order = order;
  _job = job;
  FFLedger *ledger = _ledger;
  dispatch_queue_t merging = _merging;
  void (^send)(NSDictionary<NSString *, NSNumber *> *, BOOL) =
    ^(NSDictionary<NSString *, NSNumber *> *sizes, BOOL finished) {
      dispatch_async(merging, ^{
        FFListStatus *next = [ledger add:sizes toList:list age:status.age];
        dispatch_async(dispatch_get_main_queue(), ^{
          [self takeStatus:next from:job finished:finished];
        });
      });
    };
  dispatch_async(_measuring, ^{
    NSMutableDictionary<NSString *, NSNumber *> *found = [NSMutableDictionary new];
    NSTimeInterval told = FFNow();
    for (FFCleanupGroup *group in order) {
      for (NSString *path in group.paths) {
        if (job.stopped) {
          break;
        }
        FFItemState state = [status stateOfPath:path];
        if (state == FFItemAbsent || [status sizeOfPath:path] != nil) {
          continue;
        }
        @autoreleasepool {
          found[path] = @(state == FFItemRemoved ? FFSizeOfRemoved(path)
                                                 : FFSpaceTaken(path, NULL, NULL));
        }
        if (FFNow() - told >= FFReportEvery) {
          send(found, NO);
          found = [NSMutableDictionary new];
          told = FFNow();
        }
      }
    }
    send(found, YES);
  });
}

- (void)takeStatus:(FFListStatus *)status from:(FFMeasuring *)job finished:(BOOL)finished {
  BOOL changed = NO;
  if (status != nil && status.age == _status[job.list].age) {
    _status[job.list] = status;
    changed = YES;
  }
  if (finished && _job == job) {
    _job = nil;
    changed = YES;
  }
  if (finished) {
    [self measure];
  }
  [self settle:changed];
}

- (NSString *)doing:(float *)part {
  if ([_progress[@"running"] boolValue]) {
    NSUInteger done = FFNumber(_progress[@"done"]);
    NSUInteger total = FFNumber(_progress[@"total"]);
    *part = total > 0 ? (float)done / (float)total : 0;
    if ([_progress[@"list"] isEqual:FFListPatches]) {
      return [NSString stringWithFormat:@"%@ %@, %lu of %lu",
                                        [_progress[@"verb"] isEqual:FFVerbInstall]
                                          ? @"Installing"
                                          : @"Putting back",
                                        _progress[@"current"], (unsigned long)MIN(done + 1, total),
                                        (unsigned long)total];
    }
    return [NSString stringWithFormat:@"%@ %lu of %lu",
                                      [_progress[@"verb"] isEqual:FFVerbRemove] ? @"Removing"
                                                                                : @"Putting back",
                                      (unsigned long)done, (unsigned long)total];
  }
  if (_job != nil) {
    FFListStatus *status = _status[_job.list];
    *part = status.part;
    for (FFCleanupGroup *group in _job.order) {
      if (![status groupIsMeasured:group.identifier]) {
        return [@"Measuring " stringByAppendingString:group.title];
      }
    }
    return @"Measuring";
  }
  *part = _reportedPart;
  return _reported;
}

- (void)settleAfter:(NSTimeInterval)delay {
  dispatch_time_t when =
    dispatch_time(DISPATCH_TIME_NOW, (int64_t)((delay + FFTimerSlack) * NSEC_PER_SEC));
  dispatch_after(when, dispatch_get_main_queue(), ^{
    [self settle:NO];
  });
}

- (void)settle:(BOOL)changed {
  float part = 0;
  NSString *doing = [self doing:&part];
  NSTimeInterval now = FFNow();
  if (doing != nil) {
    _endedAt = 0;
    if (_busySince == 0) {
      _busySince = now;
    }
    if (_activity == nil && now - _busySince < FFShowAfter) {
      [self settleAfter:FFShowAfter - (now - _busySince)];
    } else if (![doing isEqualToString:_activity] || part != _fraction) {
      _shownSince = _activity == nil ? now : _shownSince;
      _activity = doing;
      _fraction = part;
      changed = YES;
    }
  } else if (_activity != nil) {
    _busySince = 0;
    if (_endedAt == 0) {
      _endedAt = now;
      changed = changed || _fraction != 1;
      _fraction = 1;
    }
    NSTimeInterval until = MAX(_shownSince + FFShowAtLeast, _endedAt + FFShowFull);
    if (now < until) {
      [self settleAfter:until - now];
    } else {
      _activity = nil;
      _endedAt = 0;
      changed = YES;
    }
  } else {
    _busySince = 0;
  }
  if (changed) {
    [[NSNotificationCenter defaultCenter] postNotificationName:FFStoreChanged object:self];
  }
}

@end
