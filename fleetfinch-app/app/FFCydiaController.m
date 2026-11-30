#import "FFCydiaController.h"

#import <notify.h>

#import "FFCleanup.h"
#import "FFCleanupGroupController.h"
#import "FFKeptController.h"

static const NSTimeInterval FFHelperPatience = 30;

static NSString *FFThings(NSUInteger count) {
  return [NSString stringWithFormat:@"%lu %@", (unsigned long)count,
                                    count == 1 ? @"thing" : @"things"];
}

static BOOL FFIsOurs(NSDictionary *record) {
  return [record[@"list"] isEqual:FFListCydia];
}

static NSString *FFStateOfCydia(FFCleanupCount *total) {
  if (total.present == 0) {
    return total.removed > 0 || FFReadLift().count > 0 ? @"Removed" : @"Not installed";
  }
  return total.removed > 0 ? @"Partly removed" : @"Installed";
}

NSString *FFCydiaSummary(void) {
  return FFStateOfCydia(FFCountList(FFListCydia, NO, [NSMutableDictionary new]));
}

@implementation FFCydiaController {
  NSDictionary<NSString *, FFCleanupCount *> *_counts;
  FFCleanupCount *_total;
  BOOL _measured;
  NSDate *_asked;
  int _token;
}

- (instancetype)init {
  self = [super init];
  if (self) {
    self.title = @"Cydia";
    _token = NOTIFY_TOKEN_INVALID;
  }
  return self;
}

- (void)dealloc {
  if (_token != NOTIFY_TOKEN_INVALID) {
    notify_cancel(_token);
  }
}

- (void)viewDidLoad {
  [super viewDidLoad];
  __weak FFCydiaController *weak = self;
  notify_register_dispatch(FFCleanupChanged.UTF8String, &_token, dispatch_get_main_queue(),
                           ^(int token) {
                             [weak changed];
                           });
}

- (void)viewWillAppear:(BOOL)animated {
  [super viewWillAppear:animated];
  [self count];
}

- (BOOL)working {
  NSDictionary *progress = FFReadProgress();
  if ([progress[@"running"] boolValue]) {
    return YES;
  }
  NSDate *finished = progress[@"finished"];
  BOOL answered = [finished isKindOfClass:[NSDate class]] && _asked != nil &&
                  [finished compare:_asked] != NSOrderedAscending;
  return _asked != nil && !answered && -_asked.timeIntervalSinceNow < FFHelperPatience;
}

- (void)changed {
  if (![FFReadProgress()[@"running"] boolValue]) {
    [self count];
  }
  [self reload];
}

- (void)count {
  NSMutableDictionary<NSString *, FFCleanupCount *> *quick = [NSMutableDictionary new];
  _total = FFCountList(FFListCydia, NO, quick);
  _counts = quick;
  _measured = NO;
  [self reload];
  dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{
    NSMutableDictionary<NSString *, FFCleanupCount *> *full = [NSMutableDictionary new];
    FFCleanupCount *total = FFCountList(FFListCydia, YES, full);
    dispatch_async(dispatch_get_main_queue(), ^{
      self->_total = total;
      self->_counts = full;
      self->_measured = YES;
      [self reload];
    });
  });
}

- (NSString *)amount:(NSUInteger)count bytes:(uint64_t)bytes {
  if (count == 0) {
    return @"Nothing";
  }
  return _measured ? [NSString stringWithFormat:@"%@, %@", FFThings(count), FFFormatBytes(bytes)]
                   : FFThings(count);
}

- (void)ask:(NSString *)verb title:(NSString *)title message:(NSString *)message {
  UIAlertController *alert =
    [UIAlertController alertControllerWithTitle:title
                                        message:message
                                 preferredStyle:UIAlertControllerStyleAlert];
  __weak FFCydiaController *weak = self;
  [alert addAction:[UIAlertAction actionWithTitle:@"Cancel"
                                            style:UIAlertActionStyleCancel
                                          handler:nil]];
  [alert addAction:[UIAlertAction actionWithTitle:title
                                            style:UIAlertActionStyleDestructive
                                          handler:^(UIAlertAction *action) {
                                            [weak send:verb];
                                          }]];
  [self presentViewController:alert animated:YES completion:nil];
}

- (void)send:(NSString *)verb {
  _asked = FFSendRequest(FFListCydia, verb, @[]) != nil ? [NSDate date] : nil;
  [self reload];
  __weak FFCydiaController *weak = self;
  dispatch_time_t later =
    dispatch_time(DISPATCH_TIME_NOW, (int64_t)((FFHelperPatience + 1) * NSEC_PER_SEC));
  dispatch_after(later, dispatch_get_main_queue(), ^{
    [weak reload];
  });
}

- (NSString *)caution {
  if (FFListIsTested(FFListCydia)) {
    return @"";
  }
  return [NSString stringWithFormat:@" This was tested on other devices, not on %@ with iOS %@.",
                                    FFDeviceModel(), FFSystemVersion()];
}

- (FFSection *)summarySection {
  NSDictionary *progress = FFReadProgress();
  NSMutableArray<FFRow *> *rows = [NSMutableArray new];
  [rows addObject:[FFRow rowWithTitle:@"Cydia" detail:FFStateOfCydia(_total)]];
  [rows addObject:[FFRow rowWithTitle:@"Copies kept"
                               detail:[self amount:_total.removed bytes:_total.removedBytes]]];
  [rows addObject:[FFRow rowWithTitle:@"Still installed"
                               detail:[self amount:_total.present bytes:_total.presentBytes]]];
  if ([progress[@"running"] boolValue] && !FFIsOurs(progress)) {
    [rows addObject:[FFRow rowWithTitle:@"Working" detail:@"On stock apps and services"]];
  } else if ([progress[@"running"] boolValue]) {
    BOOL removing = [progress[@"verb"] isEqual:FFVerbRemove];
    NSString *step = [NSString stringWithFormat:@"%@ of %@: %@", progress[@"done"],
                                                progress[@"total"], progress[@"current"]];
    [rows addObject:[FFRow rowWithTitle:removing ? @"Removing" : @"Putting back" detail:step]];
  } else if ([self working]) {
    [rows addObject:[FFRow rowWithTitle:@"Working" detail:@"Waiting for the helper"]];
  }
  NSString *about = @"Removes Cydia with its package library, its start-up service and what it "
                    @"stored. The untether, OpenSSH, the shell and dpkg came from Cydia too. "
                    @"They stay, and Fleet Finch keeps them itself from then on.";
  return [FFSection sectionWithTitle:nil
                                rows:rows
                              footer:[about stringByAppendingString:[self caution]]];
}

- (FFSection *)keptSection {
  NSMutableArray<FFRow *> *rows = [NSMutableArray new];
  __weak FFCydiaController *weak = self;
  BOOL lifted = FFReadLift().count > 0;
  for (FFLiftedComponent *component in FFLiftedComponents()) {
    NSUInteger missing = FFMissingCount(component);
    NSString *said = lifted ? @"Kept by Fleet Finch" : @"Still Cydia's";
    if (missing > 0) {
      said = [NSString stringWithFormat:@"%lu missing", (unsigned long)missing];
    }
    [rows addObject:[FFRow rowWithTitle:component.title
                                 detail:said
                                 action:^{
                                   FFKeptController *page =
                                     [[FFKeptController alloc] initWithComponent:component];
                                   [weak.navigationController pushViewController:page animated:YES];
                                 }]];
  }
  return [FFSection sectionWithTitle:@"What Stays" rows:rows footer:nil];
}

- (FFSection *)groupSection {
  NSMutableArray<FFRow *> *rows = [NSMutableArray new];
  __weak FFCydiaController *weak = self;
  for (FFCleanupGroup *group in FFGroupsOfList(FFListCydia)) {
    FFCleanupCount *count = _counts[group.identifier];
    NSString *said = count.present > 0
      ? [self amount:count.present bytes:count.presentBytes]
      : (count.removed > 0 ? @"Removed" : @"Not here");
    [rows addObject:[FFRow rowWithTitle:group.title
                                 detail:said
                                 action:^{
                                   FFCleanupGroupController *page =
                                     [[FFCleanupGroupController alloc] initWithGroup:group];
                                   [weak.navigationController pushViewController:page animated:YES];
                                 }]];
  }
  return [FFSection sectionWithTitle:@"What Goes" rows:rows footer:nil];
}

- (NSString *)lastRun {
  NSDictionary *progress = FFReadProgress();
  NSDate *finished = progress[@"finished"];
  NSMutableArray<NSString *> *said = [NSMutableArray new];
  if (_asked != nil && ![self working] &&
      (![finished isKindOfClass:[NSDate class]] ||
       [finished compare:_asked] == NSOrderedAscending)) {
    [said addObject:@"The helper did not answer. Restart the device and try again."];
  }
  if (FFIsOurs(progress) && [finished isKindOfClass:[NSDate class]] &&
      [progress[@"result"] isKindOfClass:[NSString class]]) {
    [said addObject:[NSString stringWithFormat:@"Last run, %@: %@", FFFormatDay(finished),
                                               progress[@"result"]]];
    NSArray *problems = progress[@"problems"];
    if ([problems isKindOfClass:[NSArray class]] && problems.count > 0) {
      [said addObject:[NSString stringWithFormat:@"%@ to look at. The first: %@",
                                                 FFThings(problems.count), problems.firstObject]];
    }
  }
  for (NSDictionary *batch in FFReadJournal()[@"batches"]) {
    if (FFIsOurs(batch) && batch[@"restored"] == nil && batch[@"survived"] == nil) {
      [said addObject:@"Cydia's removal has not been through a restart. If the device cannot be "
                      @"reached after its next restart, Cydia is put back by itself."];
      break;
    }
  }
  return said.count > 0 ? [said componentsJoinedByString:@"\n\n"] : nil;
}

- (FFSection *)actionSection {
  NSMutableArray<FFRow *> *rows = [NSMutableArray new];
  __weak FFCydiaController *weak = self;
  BOOL idle = ![self working];
  if (idle && _total.present > 0) {
    NSString *message = [NSString stringWithFormat:@"The untether, OpenSSH, the shell and dpkg "
                                                   @"stay. Cydia goes, and a copy of all but its "
                                                   @"caches is kept so that it can be put back.%@",
                                                   [self caution]];
    [rows addObject:[FFRow buttonWithTitle:@"Remove Cydia"
                               destructive:YES
                                    action:^{
                                      [weak ask:FFVerbRemove title:@"Remove" message:message];
                                    }]];
  }
  if (idle && _total.removed > 0) {
    NSString *message = @"Cydia is copied back to where it was, and its packages are entered in "
                        @"dpkg's records again. It downloads its package lists again when it is "
                        @"opened.";
    [rows addObject:[FFRow buttonWithTitle:@"Put Cydia Back"
                               destructive:NO
                                    action:^{
                                      [weak ask:FFVerbRestore title:@"Put Back" message:message];
                                    }]];
  }
  if (rows.count == 0) {
    [rows addObject:[FFRow rowWithTitle:idle ? @"Nothing to do" : @"Working" detail:nil]];
  }
  return [FFSection sectionWithTitle:nil rows:rows footer:[self lastRun]];
}

- (NSArray<FFSection *> *)buildSections {
  if (_total == nil) {
    return @[];
  }
  return @[
    [self summarySection], [self keptSection], [self groupSection], [self actionSection]
  ];
}

@end
