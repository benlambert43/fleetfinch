#import "FFListController.h"

#import "FFChartCell.h"
#import "FFPlaceholderController.h"
#import "FFStore.h"
#import "FFTheme.h"

static NSString *const FFCellIdentifier = @"row";
static NSString *const FFChartIdentifier = @"chart";
static const CGFloat FFActivityWidth = 280;
static const CGFloat FFActivityHeight = 28;
static const CGFloat FFActivityTextSize = 12;
static const CGFloat FFActivityTextShrink = 0.75;

@implementation FFRow

+ (instancetype)rowWithTitle:(NSString *)title detail:(NSString *)detail {
  return [self rowWithTitle:title detail:detail about:nil];
}

+ (instancetype)rowWithTitle:(NSString *)title
                      detail:(NSString *)detail
                       about:(NSString *)about {
  FFRow *row = [self new];
  row.title = title;
  row.detail = detail;
  row.about = about;
  return row;
}

+ (instancetype)rowWithTitle:(NSString *)title
                      detail:(NSString *)detail
                      action:(void (^)(void))action {
  FFRow *row = [self rowWithTitle:title detail:detail about:nil];
  row.action = action;
  return row;
}

+ (instancetype)buttonWithTitle:(NSString *)title
                    destructive:(BOOL)destructive
                         action:(void (^)(void))action {
  FFRow *row = [self rowWithTitle:title detail:nil action:action];
  row.button = YES;
  row.destructive = destructive;
  return row;
}

+ (instancetype)rowWithColumns:(NSArray<NSString *> *)columns {
  FFRow *row = [self new];
  row.columns = columns;
  return row;
}

@end

@implementation FFSection

+ (instancetype)sectionWithTitle:(NSString *)title
                            rows:(NSArray<FFRow *> *)rows
                          footer:(NSString *)footer {
  FFSection *section = [self new];
  section.title = title;
  section.rows = rows;
  section.count = rows.count;
  section.footer = footer;
  return section;
}

+ (instancetype)sectionWithTitle:(NSString *)title
                           count:(NSUInteger)count
                          footer:(NSString *)footer
                           rowAt:(FFRow * (^)(NSUInteger index))rowAt {
  FFSection *section = [self new];
  section.title = title;
  section.count = count;
  section.footer = footer;
  section.rowAt = rowAt;
  return section;
}

- (FFRow *)rowAtIndex:(NSUInteger)index {
  return self.rowAt != nil ? self.rowAt(index) : self.rows[index];
}

@end

static BOOL FFSameText(NSString *one, NSString *other) {
  return one == other || [one isEqualToString:other];
}

static BOOL FFSameLayout(NSArray<FFSection *> *old, NSArray<FFSection *> *sections) {
  if (old == nil || old.count != sections.count) {
    return NO;
  }
  for (NSUInteger index = 0; index < sections.count; index++) {
    FFSection *one = old[index];
    FFSection *other = sections[index];
    if (one.count != other.count || !FFSameText(one.title, other.title) ||
        !FFSameText(one.footer, other.footer) ||
        !(one.widths == other.widths || [one.widths isEqual:other.widths])) {
      return NO;
    }
  }
  return YES;
}

@implementation FFListController {
  NSArray<FFSection *> *_sections;
  BOOL _stale;
  UILabel *_doing;
  UIProgressView *_bar;
}

- (instancetype)init {
  return [super initWithStyle:UITableViewStyleGrouped];
}

- (void)viewDidLoad {
  [super viewDidLoad];
  [[NSNotificationCenter defaultCenter] addObserver:self
                                           selector:@selector(storeChanged)
                                               name:FFStoreChanged
                                             object:nil];
  [self reload];
}

- (void)addActivityItem {
  UIView *box =
    [[UIView alloc] initWithFrame:CGRectMake(0, 0, FFActivityWidth, FFActivityHeight)];
  _doing = [[UILabel alloc] initWithFrame:CGRectMake(0, 2, FFActivityWidth, 16)];
  _doing.font = [UIFont monospacedDigitSystemFontOfSize:FFActivityTextSize
                                                 weight:UIFontWeightRegular];
  _doing.textColor = FFMutedColor();
  _doing.textAlignment = NSTextAlignmentCenter;
  _doing.lineBreakMode = NSLineBreakByTruncatingMiddle;
  _doing.adjustsFontSizeToFitWidth = YES;
  _doing.minimumScaleFactor = FFActivityTextShrink;
  _bar = [[UIProgressView alloc] initWithProgressViewStyle:UIProgressViewStyleDefault];
  _bar.frame = CGRectMake(0, 22, FFActivityWidth, 2);
  [box addSubview:_doing];
  [box addSubview:_bar];
  self.toolbarItems = @[
    [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemFlexibleSpace
                                                  target:nil
                                                  action:nil],
    [[UIBarButtonItem alloc] initWithCustomView:box],
    [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemFlexibleSpace
                                                  target:nil
                                                  action:nil],
  ];
}

- (void)viewWillAppear:(BOOL)animated {
  [super viewWillAppear:animated];
  if (_stale) {
    [self reload];
  }
  [self showActivity:animated];
}

- (void)viewDidAppear:(BOOL)animated {
  [super viewDidAppear:animated];
  if (self.tableView.contentOffset.y > [self endOffset]) {
    [self goToEnd];
  }
  [[FFStore shared] measureList:nil first:nil];
}

- (NSArray<FFSection *> *)buildSections {
  return @[];
}

- (void)storeChanged {
  if (self.view.window == nil) {
    _stale = YES;
    return;
  }
  UITableView *table = self.tableView;
  BOOL atEnd = !table.tracking && !table.decelerating &&
               [self endOffset] > -table.contentInset.top &&
               table.contentOffset.y >= [self endOffset] - 1;
  [self reload];
  [self showActivity:YES];
  if (atEnd) {
    [self goToEnd];
  }
}

- (void)showActivity:(BOOL)animated {
  FFStore *store = [FFStore shared];
  NSString *doing = store.activity;
  UINavigationController *navigation = self.navigationController;
  if (doing != nil) {
    if (_bar == nil) {
      [self addActivityItem];
    }
    _doing.text = doing;
    [_bar setProgress:store.fraction animated:animated && !navigation.toolbarHidden];
  }
  if (navigation.toolbarHidden != (doing == nil)) {
    [navigation setToolbarHidden:doing == nil animated:animated];
  }
}

- (CGFloat)endOffset {
  UITableView *table = self.tableView;
  return MAX(table.contentSize.height + table.contentInset.bottom - table.bounds.size.height,
             -table.contentInset.top);
}

- (void)goToEnd {
  UITableView *table = self.tableView;
  [self.navigationController.view layoutIfNeeded];
  [table layoutIfNeeded];
  CGPoint end = CGPointMake(table.contentOffset.x, [self endOffset]);
  if (fabs(end.y - table.contentOffset.y) >= 1) {
    [table setContentOffset:end animated:YES];
  }
}

- (void)reload {
  _stale = NO;
  NSArray<FFSection *> *sections = [self buildSections];
  BOOL same = FFSameLayout(_sections, sections);
  _sections = sections;
  if (!same) {
    [self.tableView reloadData];
    return;
  }
  for (UITableViewCell *cell in self.tableView.visibleCells) {
    NSIndexPath *path = [self.tableView indexPathForCell:cell];
    if (path != nil) {
      [self fill:cell at:path];
    }
  }
}

- (FFRow *)rowAtIndexPath:(NSIndexPath *)indexPath {
  return [_sections[indexPath.section] rowAtIndex:(NSUInteger)indexPath.row];
}

- (void)fill:(UITableViewCell *)cell at:(NSIndexPath *)indexPath {
  FFRow *row = [self rowAtIndexPath:indexPath];
  if ([cell isKindOfClass:[FFChartCell class]]) {
    [(FFChartCell *)cell show:row in:_sections[indexPath.section]];
    return;
  }
  cell.textLabel.text = row.title;
  cell.detailTextLabel.text = row.detail;
  BOOL acts = row.about != nil || row.action != nil;
  UIColor *ink = row.destructive ? FFWarningColor() : FFTintColor();
  cell.textLabel.textColor = row.button ? ink : [UIColor blackColor];
  cell.accessoryType = acts && !row.button ? UITableViewCellAccessoryDisclosureIndicator
                                           : UITableViewCellAccessoryNone;
  cell.selectionStyle = acts ? UITableViewCellSelectionStyleDefault
                             : UITableViewCellSelectionStyleNone;
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
  return (NSInteger)_sections.count;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
  return (NSInteger)_sections[section].count;
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
  return _sections[section].title;
}

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
  return _sections[section].footer;
}

- (UITableViewCell *)tableView:(UITableView *)tableView
         cellForRowAtIndexPath:(NSIndexPath *)indexPath {
  BOOL chart = _sections[indexPath.section].widths != nil;
  UITableViewCell *cell =
    [tableView dequeueReusableCellWithIdentifier:chart ? FFChartIdentifier : FFCellIdentifier];
  if (cell == nil && chart) {
    cell = [[FFChartCell alloc] initWithStyle:UITableViewCellStyleDefault
                              reuseIdentifier:FFChartIdentifier];
  } else if (cell == nil) {
    cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleValue1
                                  reuseIdentifier:FFCellIdentifier];
    cell.detailTextLabel.textColor = FFMutedColor();
  }
  [self fill:cell at:indexPath];
  return cell;
}

- (NSIndexPath *)tableView:(UITableView *)tableView
  willSelectRowAtIndexPath:(NSIndexPath *)indexPath {
  FFRow *row = [self rowAtIndexPath:indexPath];
  return row.about != nil || row.action != nil ? indexPath : nil;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
  FFRow *row = [self rowAtIndexPath:indexPath];
  if (row.action != nil) {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    row.action();
    return;
  }
  FFPlaceholderController *placeholder =
    [[FFPlaceholderController alloc] initWithTitle:row.title about:row.about];
  [self.navigationController pushViewController:placeholder animated:YES];
}

@end
