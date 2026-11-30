#import "FFUtilitiesController.h"

#import <QuartzCore/QuartzCore.h>

#import "FFCleanupController.h"
#import "FFCydiaController.h"
#import "FFOnboardingController.h"
#import "FFPatchesController.h"
#import "FFStore.h"
#import "FFTheme.h"

static const CGFloat FFRunTop = 24;
static const CGFloat FFRunHeight = 52;
static const CGFloat FFRunBelow = 4;
static const CGFloat FFRunCorner = 10;
static const CGFloat FFRunTextSize = 20;
static const CGFloat FFRunEdge = 16;

static UIImage *FFFilled(UIColor *color) {
  UIGraphicsBeginImageContextWithOptions(CGSizeMake(1, 1), YES, 0);
  [color setFill];
  UIRectFill(CGRectMake(0, 0, 1, 1));
  UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
  UIGraphicsEndImageContext();
  return image;
}

static NSString *FFCount(NSUInteger count, NSString *one, NSString *many) {
  return [NSString stringWithFormat:@"%lu %@", (unsigned long)count, count == 1 ? one : many];
}

@implementation FFUtilitiesController {
  UIView *_header;
  UIButton *_run;
}

- (void)viewDidAppear:(BOOL)animated {
  [super viewDidAppear:animated];
  [[FFStore shared] refresh];
}

- (BOOL)onboardingIsNeeded {
  FFStore *store = [FFStore shared];
  FFListStatus *stock = [store statusOfList:FFListStock];
  FFListStatus *cydia = [store statusOfList:FFListCydia];
  if (stock == nil || cydia == nil || store.patches == nil ||
      FFOnboardingIsLive(store.onboarding)) {
    return NO;
  }
  return stock.total.present > 0 || cydia.total.present > 0 || [store pendingPatches].count > 0;
}

- (UIView *)header {
  if (_header == nil) {
    _run = [UIButton buttonWithType:UIButtonTypeCustom];
    [_run setTitle:@"Run Onboarding" forState:UIControlStateNormal];
    [_run setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    _run.titleLabel.font = [UIFont systemFontOfSize:FFRunTextSize weight:UIFontWeightSemibold];
    [_run setBackgroundImage:FFFilled(FFBlueColor()) forState:UIControlStateNormal];
    [_run setBackgroundImage:FFFilled(FFDeepBlueColor()) forState:UIControlStateHighlighted];
    _run.layer.cornerRadius = FFRunCorner;
    _run.clipsToBounds = YES;
    [_run addTarget:self action:@selector(askToRun) forControlEvents:UIControlEventTouchUpInside];
    _header = [[UIView alloc]
      initWithFrame:CGRectMake(0, 0, self.tableView.bounds.size.width,
                               FFRunTop + FFRunHeight + FFRunBelow)];
    [_header addSubview:_run];
  }
  return _header;
}

- (void)placeRun {
  if (_run == nil) {
    return;
  }
  CGFloat width = self.tableView.bounds.size.width;
  CGRect readable = self.tableView.readableContentGuide.layoutFrame;
  CGFloat x = MAX(FFRunEdge, CGRectGetMinX(readable));
  CGFloat right = MIN(width - FFRunEdge, CGRectGetMaxX(readable));
  if (right <= x) {
    x = FFRunEdge;
    right = width - FFRunEdge;
  }
  _run.frame = CGRectMake(x, FFRunTop, right - x, FFRunHeight);
}

- (void)reload {
  [super reload];
  BOOL wanted = [self onboardingIsNeeded];
  if (wanted != (self.tableView.tableHeaderView != nil)) {
    self.tableView.tableHeaderView = wanted ? [self header] : nil;
  }
  [self placeRun];
}

- (void)viewDidLayoutSubviews {
  [super viewDidLayoutSubviews];
  [self placeRun];
}

- (void)tell:(NSString *)title message:(NSString *)message {
  UIAlertController *alert =
    [UIAlertController alertControllerWithTitle:title
                                        message:message
                                 preferredStyle:UIAlertControllerStyleAlert];
  [alert addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleCancel handler:nil]];
  [self presentViewController:alert animated:YES completion:nil];
}

- (void)askToRun {
  if (![self onboardingIsNeeded]) {
    return;
  }
  FFStore *store = [FFStore shared];
  NSUInteger stock = [store statusOfList:FFListStock].total.present;
  NSUInteger cydia = [store statusOfList:FFListCydia].total.present;
  NSUInteger upgrades = [store pendingPatches].count;
  NSMutableArray<NSString *> *steps = [NSMutableArray new];
  if (stock > 0) {
    [steps addObject:[NSString stringWithFormat:@"Remove the stock apps and services (%@)",
                                                FFCount(stock, @"thing", @"things")]];
  }
  if (cydia > 0) {
    [steps addObject:@"Remove Cydia"];
  }
  if (upgrades > 0) {
    [steps addObject:[@"Install " stringByAppendingString:FFCount(upgrades, @"upgrade",
                                                                  @"upgrades")]];
  }
  NSString *message = [NSString
    stringWithFormat:@"%@\n\nThe device restarts after %@ and cannot be used until onboarding "
                     @"is complete. What onboarding changes cannot be undone.",
                     [steps componentsJoinedByString:@"\n"],
                     steps.count == 1 ? @"it" : @"each of these"];
  UIAlertController *alert =
    [UIAlertController alertControllerWithTitle:@"Run Onboarding"
                                        message:message
                                 preferredStyle:UIAlertControllerStyleAlert];
  __weak FFUtilitiesController *weak = self;
  [alert addAction:[UIAlertAction actionWithTitle:@"Cancel"
                                            style:UIAlertActionStyleCancel
                                          handler:nil]];
  [alert addAction:[UIAlertAction actionWithTitle:@"Run"
                                            style:UIAlertActionStyleDestructive
                                          handler:^(UIAlertAction *action) {
                                            [weak run];
                                          }]];
  [self presentViewController:alert animated:YES completion:nil];
}

- (void)run {
  NSDate *asked = [NSDate date];
  if (FFSendRequest(FFListOnboarding, FFVerbRun, @[]) == nil) {
    [self tell:@"Onboarding did not start" message:@"The request could not be written."];
    return;
  }
  [FFOnboardingController showAfterAsking:asked];
}

- (NSArray<FFSection *> *)buildSections {
  __weak FFUtilitiesController *weak = self;
  return @[
    [FFSection sectionWithTitle:@"Progress"
                           rows:@[
                             [FFRow rowWithTitle:@"Stock apps and services"
                                          detail:FFCleanupSummary()],
                             [FFRow rowWithTitle:@"Cydia" detail:FFCydiaSummary()],
                             [FFRow rowWithTitle:@"Patches" detail:FFPatchesSummary()],
                           ]
                         footer:nil],
    [FFSection
      sectionWithTitle:@"Clean Up"
                  rows:@[
                    [FFRow rowWithTitle:@"Stock Apps and Services"
                                 detail:nil
                                 action:^{
                                   [weak.navigationController
                                     pushViewController:[FFCleanupController new]
                                               animated:YES];
                                 }],
                    [FFRow rowWithTitle:@"Cydia"
                                 detail:nil
                                 action:^{
                                   [weak.navigationController
                                     pushViewController:[FFCydiaController new]
                                               animated:YES];
                                 }],
                  ]
                footer:nil],
    [FFSection sectionWithTitle:@"Patches"
                           rows:@[
                             [FFRow rowWithTitle:@"Apply patches"
                                          detail:nil
                                          action:^{
                                            [weak.navigationController
                                              pushViewController:[FFPatchesController new]
                                                        animated:YES];
                                          }],
                           ]
                         footer:nil],
  ];
}

@end
