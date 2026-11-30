#import "FFPatchesController.h"

#import "FFChartCell.h"
#import "FFStore.h"

static const CGFloat FFPlainHeight = 44;
static const CGFloat FFNarrowScreen = 375;
static const CGFloat FFNarrowButtonSize = 14;
static const NSUInteger FFCurrentColumn = 3;
static const NSTimeInterval FFHelperPatience = 30;

static NSString *FFUpgradeCount(NSUInteger count) {
  return [NSString stringWithFormat:@"%lu %@", (unsigned long)count,
                                    count == 1 ? @"upgrade" : @"upgrades"];
}

static FFRow *FFHeadings(void) {
  FFRow *row = [FFRow rowWithColumns:@[
    @"Package name", @"Package version", @"Satisfies dependency for app(s)", @"Current version"
  ]];
  row.heading = YES;
  return row;
}

static NSString *FFMissing(FFDependency *item) {
  if (item.recorded != nil) {
    return @"Not checked";
  }
  return item.plist != nil || item.file != nil ? @"Not found" : @"Not installed";
}

static FFRow *FFLine(FFDependency *item, NSString *installed, NSString *users) {
  NSString *current = item.current ?: @"Not known";
  if (item.successor != nil) {
    current = [NSString stringWithFormat:@"%@\n(%@)", current, item.successor];
  }
  FFRow *row =
    [FFRow rowWithColumns:@[ item.identifier, installed ?: FFMissing(item), users, current ]];
  if (FFVersionIsNewer(item.current, installed)) {
    row.marked = [NSIndexSet indexSetWithIndex:FFCurrentColumn];
  }
  return row;
}

static NSString *FFUsers(FFDependency *item, NSArray<NSString *> *apps) {
  NSMutableArray<NSString *> *others = [apps mutableCopy];
  [others removeObjectsInArray:item.parts];
  if (apps.count > 1 && others.count == 0) {
    return @"Everything";
  }
  if (apps.count > 2 && others.count == 1) {
    return [@"Everything but " stringByAppendingString:others.firstObject];
  }
  return [item.parts componentsJoinedByString:@", "];
}

static NSString *FFAbout(FFDependencyList *list) {
  NSString *checked =
    list.checked != nil ? [@", looked up on " stringByAppendingString:list.checked] : @"";
  return [NSString
    stringWithFormat:@"Package version is what this device has. Current version is the newest "
                     @"release of the software%@, highlighted where it is newer than what is "
                     @"here. A name in brackets is the name the software goes by now. The source "
                     @"these packages came from has nothing newer.\n\nA part is listed beside a "
                     @"package when it is made of it, or when one of its packages declares it, "
                     @"loads a library of it or runs a program of it, directly or through another "
                     @"package.",
                     checked];
}

static NSString *FFAboutSystem(FFDependencyList *list, NSString *build) {
  BOOL same = build == nil || [list.build isEqualToString:build];
  NSString *here = same ? @"" : [NSString stringWithFormat:@", and this device runs %@", build];
  return [NSString
    stringWithFormat:@"The rest of what the system volume holds that has releases of its own: "
                     @"iOS with Safari and its web engine, its trusted certificates and time "
                     @"zone data, the libraries and programs of other projects that are built "
                     @"into iOS, the launch tool the jailbreak added, and Fleet Finch's own "
                     @"packages. A version from inside iOS was read on build %@ and is shown on "
                     @"that build only%@.\n\nEverything is the four parts above, Fleet Finch, "
                     @"Finch Logs, Safari, Settings and iOS, which stands for its own services. "
                     @"What each of them needs was worked out on %@ from the libraries its "
                     @"programs link.",
                     list.build, here, list.model];
}

@implementation FFPatchesController {
  NSArray<FFSection *> *_charts;
  NSArray *_lines;
  NSArray<NSArray<NSNumber *> *> *_heights;
  CGFloat _width;
  NSUInteger _lead;
  NSDate *_asked;
}

- (instancetype)init {
  self = [super init];
  if (self) {
    self.title = @"Apply patches";
    UIBarButtonItem *upgrade = [[UIBarButtonItem alloc] initWithTitle:@"Install all upgrades"
                                                                style:UIBarButtonItemStylePlain
                                                               target:self
                                                               action:@selector(askToInstall)];
    CGSize screen = [UIScreen mainScreen].bounds.size;
    if (MIN(screen.width, screen.height) < FFNarrowScreen) {
      UIFont *smaller = [UIFont systemFontOfSize:FFNarrowButtonSize];
      [upgrade setTitleTextAttributes:@{NSFontAttributeName : smaller}
                             forState:UIControlStateNormal];
    }
    self.navigationItem.rightBarButtonItem = upgrade;
  }
  return self;
}

- (void)viewDidAppear:(BOOL)animated {
  [super viewDidAppear:animated];
  [[FFStore shared] refresh];
}

- (void)viewDidLayoutSubviews {
  [super viewDidLayoutSubviews];
  CGFloat width = self.tableView.bounds.size.width;
  if (width != _width) {
    _width = width;
    _heights = nil;
    [self askForHeights];
  }
}

- (BOOL)working {
  NSDictionary *progress = [FFStore shared].progress;
  if ([progress[@"running"] boolValue]) {
    return YES;
  }
  NSDate *finished = progress[@"finished"];
  BOOL answered = [finished isKindOfClass:[NSDate class]] && _asked != nil &&
                  [finished compare:_asked] != NSOrderedAscending;
  return _asked != nil && !answered && -_asked.timeIntervalSinceNow < FFHelperPatience;
}

- (void)tell:(NSString *)title message:(NSString *)message {
  UIAlertController *alert =
    [UIAlertController alertControllerWithTitle:title
                                        message:message
                                 preferredStyle:UIAlertControllerStyleAlert];
  [alert addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleCancel handler:nil]];
  [self presentViewController:alert animated:YES completion:nil];
}

- (void)askToInstall {
  FFStore *store = [FFStore shared];
  if (store.patches == nil || [self working]) {
    return;
  }
  NSArray<FFPatch *> *pending = [store pendingPatches];
  if (pending.count == 0) {
    NSString *message =
      store.patches.count == 0
        ? @"No upgrade came with this version of Fleet Finch."
        : @"Every upgrade that came with this version of Fleet Finch is installed. A row that "
          @"is still highlighted is software these upgrades do not replace, such as iOS's own "
          @"copies of its libraries.";
    [self tell:@"Nothing to install" message:message];
    return;
  }
  NSMutableArray<NSString *> *names = [NSMutableArray new];
  for (FFPatch *patch in pending) {
    [names addObject:[NSString stringWithFormat:@"%lu. %@", (unsigned long)names.count + 1,
                                                patch.name]];
  }
  NSString *message = [NSString
    stringWithFormat:@"Fleet Finch installs %@, one at a time and in this order, and stops at "
                     @"the first that fails:\n\n%@\n\nIt keeps what each one replaces, so "
                     @"that it can be put back.",
                     FFUpgradeCount(pending.count), [names componentsJoinedByString:@"\n"]];
  UIAlertController *alert =
    [UIAlertController alertControllerWithTitle:@"Install all upgrades"
                                        message:message
                                 preferredStyle:UIAlertControllerStyleAlert];
  __weak FFPatchesController *weak = self;
  [alert addAction:[UIAlertAction actionWithTitle:@"Cancel"
                                            style:UIAlertActionStyleCancel
                                          handler:nil]];
  [alert addAction:[UIAlertAction actionWithTitle:@"Install"
                                            style:UIAlertActionStyleDefault
                                          handler:^(UIAlertAction *action) {
                                            [weak send];
                                          }]];
  [self presentViewController:alert animated:YES completion:nil];
}

- (void)send {
  _asked = FFSendRequest(FFListPatches, FFVerbInstall, @[]) != nil ? [NSDate date] : nil;
  if (_asked == nil) {
    [self tell:@"Nothing was installed" message:@"The request could not be written."];
    return;
  }
  [self reload];
  __weak FFPatchesController *weak = self;
  dispatch_time_t later =
    dispatch_time(DISPATCH_TIME_NOW, (int64_t)((FFHelperPatience + 1) * NSEC_PER_SEC));
  dispatch_after(later, dispatch_get_main_queue(), ^{
    [weak giveUp];
  });
}

- (void)giveUp {
  if (_asked == nil || [self working]) {
    return;
  }
  NSDate *finished = [FFStore shared].progress[@"finished"];
  if ([finished isKindOfClass:[NSDate class]] && [finished compare:_asked] != NSOrderedAscending) {
    return;
  }
  _asked = nil;
  [self reload];
  [self tell:@"Nothing was installed"
     message:@"The helper that installs upgrades did not answer. Try again, or restart the "
             @"device first."];
}

- (void)follow {
  self.navigationItem.rightBarButtonItem.enabled = ![self working];
  NSDictionary *progress = [FFStore shared].progress;
  NSDate *finished = progress[@"finished"];
  if (_asked == nil || [progress[@"running"] boolValue] ||
      ![progress[@"list"] isEqual:FFListPatches] || ![finished isKindOfClass:[NSDate class]] ||
      [finished compare:_asked] == NSOrderedAscending || self.presentedViewController != nil) {
    return;
  }
  _asked = nil;
  self.navigationItem.rightBarButtonItem.enabled = YES;
  NSArray *problems = [progress[@"problems"] isKindOfClass:[NSArray class]] ? progress[@"problems"]
                                                                            : @[];
  NSString *result =
    [progress[@"result"] isKindOfClass:[NSString class]] ? progress[@"result"] : @"Finished";
  NSString *message =
    problems.count > 0
      ? [problems componentsJoinedByString:@"\n\n"]
      : @"After the next restart Fleet Finch checks that the device can still be reached and "
        @"that each upgrade still passes its own checks, and puts back what was installed if "
        @"not.";
  [self tell:result message:message];
}

- (void)reload {
  NSArray<NSArray<NSNumber *> *> *before = _heights;
  [super reload];
  [self follow];
  NSArray<NSArray<NSNumber *> *> *after = [self heights];
  BOOL same = before.count == after.count;
  for (NSUInteger chart = 0; same && chart < after.count; chart++) {
    same = before[chart].count == after[chart].count;
  }
  if (before != nil && same && ![before isEqual:after]) {
    [self askForHeights];
  }
}

- (NSArray<NSArray<NSNumber *> *> *)heights {
  CGFloat width = self.tableView.bounds.size.width;
  if (_heights != nil && width == _width) {
    return _heights;
  }
  NSMutableArray<NSArray<NSNumber *> *> *heights = [NSMutableArray new];
  for (FFSection *chart in _charts) {
    NSMutableArray<NSNumber *> *rows = [NSMutableArray new];
    for (FFRow *row in chart.rows) {
      [rows addObject:@([FFChartCell heightOf:row in:chart width:width])];
    }
    [heights addObject:rows];
  }
  _heights = heights;
  _width = width;
  return heights;
}

- (void)askForHeights {
  [self.tableView beginUpdates];
  [self.tableView endUpdates];
}

- (CGFloat)tableView:(UITableView *)tableView heightForRowAtIndexPath:(NSIndexPath *)indexPath {
  NSArray<NSArray<NSNumber *> *> *heights = [self heights];
  if ((NSUInteger)indexPath.section < _lead) {
    return FFPlainHeight;
  }
  NSUInteger chart = (NSUInteger)indexPath.section - _lead;
  NSUInteger row = (NSUInteger)indexPath.row;
  if (chart >= heights.count || row >= heights[chart].count) {
    return FFPlainHeight;
  }
  return (CGFloat)heights[chart][row].doubleValue;
}

- (FFSection *)chartTitled:(NSString *)title rows:(NSArray<FFRow *> *)rows about:(NSString *)about {
  FFSection *chart = [FFSection sectionWithTitle:title rows:rows footer:about];
  chart.widths = @[ @148, @116, @258, @114 ];
  chart.narrowWidths = @[ @74, @64, @68, @72 ];
  return chart;
}

- (FFSection *)upgradesSection {
  FFStore *store = [FFStore shared];
  NSMutableArray<FFRow *> *rows = [NSMutableArray new];
  for (FFPatch *patch in store.patches) {
    NSString *state = @"Not installed";
    if ([store patchAwaitsRestart:patch]) {
      state = @"Installed, on trial until a restart";
    } else if ([store patchIsInstalled:patch]) {
      state = @"Installed";
    }
    [rows addObject:[FFRow rowWithTitle:patch.name detail:state]];
  }
  if (rows.count == 0) {
    [rows addObject:[FFRow rowWithTitle:@"Upgrades" detail:@"None in this version"]];
  }
  return [FFSection
    sectionWithTitle:@"Upgrades in This Version"
                rows:rows
              footer:@"Install all upgrades installs these one at a time, in this order, and "
                     @"keeps what each one replaces. Once one is installed, the rows of the "
                     @"charts below that it upgrades show its version."];
}

- (NSArray<FFSection *> *)buildSections {
  FFStore *store = [FFStore shared];
  FFDependencyList *list = store.dependencies;
  _lead = 0;
  if (list == nil) {
    [self keep:nil];
    return @[
      [FFSection sectionWithTitle:@"Dependencies"
                             rows:@[ [FFRow rowWithTitle:@"Packages" detail:@"Checking"] ]
                           footer:nil],
    ];
  }
  NSMutableArray<FFRow *> *packages = [NSMutableArray arrayWithObject:FFHeadings()];
  for (FFDependency *dependency in list.packages) {
    NSString *installed = [store versionOfPackage:dependency.identifier];
    NSString *users = [dependency.parts componentsJoinedByString:@", "];
    [packages addObject:FFLine(dependency, installed, users)];
  }
  NSMutableArray<FFSection *> *charts = [NSMutableArray new];
  [charts addObject:[self chartTitled:@"Dependencies" rows:packages about:FFAbout(list)]];
  NSMutableArray<FFRow *> *system = [NSMutableArray arrayWithObject:FFHeadings()];
  for (FFDependency *item in list.system) {
    NSString *installed = [store versionOfSystemItem:item.identifier];
    [system addObject:FFLine(item, installed, FFUsers(item, list.apps))];
  }
  if (list.system.count > 0) {
    [charts addObject:[self chartTitled:@"Rest of the System"
                                   rows:system
                                  about:FFAboutSystem(list, store.build)]];
  }
  [self keep:charts];
  _lead = 1;
  return [@[ [self upgradesSection] ] arrayByAddingObjectsFromArray:charts];
}

- (void)keep:(NSArray<FFSection *> *)charts {
  NSMutableArray *lines = [NSMutableArray new];
  for (FFSection *chart in charts) {
    for (FFRow *row in chart.rows) {
      [lines addObject:@[ row.columns, row.marked ?: [NSIndexSet indexSet] ]];
    }
  }
  if (![lines isEqual:_lines]) {
    _heights = nil;
  }
  _lines = lines;
  _charts = charts;
}

@end
