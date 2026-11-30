#import "FFPatchesController.h"

#import "FFChartCell.h"
#import "FFStore.h"

static const CGFloat FFPlainHeight = 44;
static const CGFloat FFNarrowScreen = 375;
static const CGFloat FFNarrowButtonSize = 14;
static const NSUInteger FFCurrentColumn = 3;

static FFRow *FFHeadings(void) {
  FFRow *row = [FFRow rowWithColumns:@[
    @"Package name", @"Package version", @"Satisfies dependency for app(s)", @"Current version"
  ]];
  row.heading = YES;
  return row;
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

@implementation FFPatchesController {
  FFSection *_chart;
  NSArray<NSNumber *> *_heights;
  CGFloat _width;
}

- (instancetype)init {
  self = [super init];
  if (self) {
    self.title = @"Apply patches";
    UIBarButtonItem *upgrade = [[UIBarButtonItem alloc] initWithTitle:@"Install all upgrades"
                                                                style:UIBarButtonItemStylePlain
                                                               target:nil
                                                               action:NULL];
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

- (void)reload {
  NSArray<NSNumber *> *before = _heights;
  [super reload];
  NSArray<NSNumber *> *after = [self heights];
  if (before != nil && before.count == after.count && ![before isEqual:after]) {
    [self askForHeights];
  }
}

- (NSArray<NSNumber *> *)heights {
  CGFloat width = self.tableView.bounds.size.width;
  if (_heights != nil && width == _width) {
    return _heights;
  }
  NSMutableArray<NSNumber *> *heights = [NSMutableArray new];
  for (FFRow *row in _chart.rows) {
    [heights addObject:@([FFChartCell heightOf:row in:_chart width:width])];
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
  NSArray<NSNumber *> *heights = [self heights];
  NSUInteger row = (NSUInteger)indexPath.row;
  return row < heights.count ? (CGFloat)heights[row].doubleValue : FFPlainHeight;
}

- (NSArray<FFSection *> *)buildSections {
  FFStore *store = [FFStore shared];
  FFDependencyList *list = store.dependencies;
  _heights = nil;
  if (list == nil) {
    _chart = nil;
    return @[
      [FFSection sectionWithTitle:@"Dependencies"
                             rows:@[ [FFRow rowWithTitle:@"Packages" detail:@"Checking"] ]
                           footer:nil],
    ];
  }
  NSMutableArray<FFRow *> *rows = [NSMutableArray arrayWithObject:FFHeadings()];
  for (FFDependency *dependency in list.packages) {
    NSString *installed = [store versionOfPackage:dependency.identifier];
    NSString *current = dependency.current ?: @"Not known";
    if (dependency.successor != nil) {
      current = [NSString stringWithFormat:@"%@\n(%@)", current, dependency.successor];
    }
    FFRow *row = [FFRow rowWithColumns:@[
      dependency.identifier, installed ?: @"Not installed",
      [dependency.parts componentsJoinedByString:@", "], current
    ]];
    if (FFVersionIsNewer(dependency.current, installed)) {
      row.marked = [NSIndexSet indexSetWithIndex:FFCurrentColumn];
    }
    [rows addObject:row];
  }
  _chart = [FFSection sectionWithTitle:@"Dependencies" rows:rows footer:FFAbout(list)];
  _chart.widths = @[ @148, @116, @258, @114 ];
  _chart.narrowWidths = @[ @76, @64, @67, @68 ];
  return @[ _chart ];
}

@end
