#import "FFOnboardingGate.h"

#import <QuartzCore/QuartzCore.h>

#import "FFCleanupController.h"
#import "FFCydiaController.h"
#import "FFOnboardingController.h"
#import "FFPatchesController.h"
#import "FFStore.h"
#import "FFTheme.h"

static NSString *const FFOnboardedKey = @"FFOnboarded";
static const CGFloat FFGateWidth = 420;
static const CGFloat FFGateEdge = 24;
static const CGFloat FFGateGap = 24;
static const CGFloat FFGateRowGap = 6;
static const CGFloat FFGateTitleSize = 28;
static const CGFloat FFGateTextSize = 17;
static const CGFloat FFGateNoteSize = 15;
static const CGFloat FFRunHeight = 52;
static const CGFloat FFRunCorner = 10;
static const CGFloat FFRunTextSize = 20;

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

static UILabel *FFGateLabel(CGFloat size, CGFloat weight, UIColor *color) {
  UILabel *label = [UILabel new];
  label.font = [UIFont systemFontOfSize:size weight:weight];
  label.textColor = color;
  label.textAlignment = NSTextAlignmentCenter;
  label.numberOfLines = 0;
  return label;
}

@implementation FFOnboardingGate {
  __weak UIViewController *_root;
  UIView *_cover;
  UIStackView *_rows;
  UILabel *_stock;
  UILabel *_cydia;
  UILabel *_patches;
  UILabel *_note;
  UIButton *_run;
}

+ (void)coverRoot:(UIViewController *)root {
  static FFOnboardingGate *gate;
  gate = [[FFOnboardingGate alloc] initWithRoot:root];
}

- (instancetype)initWithRoot:(UIViewController *)root {
  self = [super init];
  if (self) {
    _root = root;
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(update)
                                                 name:FFStoreChanged
                                               object:nil];
    [self update];
  }
  return self;
}

- (void)dealloc {
  [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)build {
  _cover = [UIView new];
  _cover.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
  _cover.backgroundColor = [UIColor groupTableViewBackgroundColor];
  _cover.accessibilityViewIsModal = YES;
  UILabel *title = FFGateLabel(FFGateTitleSize, UIFontWeightBold, [UIColor blackColor]);
  title.text = @"Onboarding";
  _stock = FFGateLabel(FFGateTextSize, UIFontWeightRegular, [UIColor blackColor]);
  _cydia = FFGateLabel(FFGateTextSize, UIFontWeightRegular, [UIColor blackColor]);
  _patches = FFGateLabel(FFGateTextSize, UIFontWeightRegular, [UIColor blackColor]);
  _rows = [[UIStackView alloc] initWithArrangedSubviews:@[ _stock, _cydia, _patches ]];
  _rows.axis = UILayoutConstraintAxisVertical;
  _rows.spacing = FFGateRowGap;
  _run = [UIButton buttonWithType:UIButtonTypeCustom];
  [_run setTitle:@"Run Onboarding" forState:UIControlStateNormal];
  [_run setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
  _run.titleLabel.font = [UIFont systemFontOfSize:FFRunTextSize weight:UIFontWeightSemibold];
  [_run setBackgroundImage:FFFilled(FFBlueColor()) forState:UIControlStateNormal];
  [_run setBackgroundImage:FFFilled(FFDeepBlueColor()) forState:UIControlStateHighlighted];
  _run.layer.cornerRadius = FFRunCorner;
  _run.clipsToBounds = YES;
  [_run addTarget:self action:@selector(askToRun) forControlEvents:UIControlEventTouchUpInside];
  _note = FFGateLabel(FFGateNoteSize, UIFontWeightRegular, FFMutedColor());
  UIStackView *stack =
    [[UIStackView alloc] initWithArrangedSubviews:@[ title, _rows, _run, _note ]];
  stack.axis = UILayoutConstraintAxisVertical;
  stack.spacing = FFGateGap;
  stack.translatesAutoresizingMaskIntoConstraints = NO;
  [_cover addSubview:stack];
  NSLayoutConstraint *wide =
    [stack.widthAnchor constraintEqualToAnchor:_cover.widthAnchor constant:-2 * FFGateEdge];
  wide.priority = UILayoutPriorityDefaultHigh;
  [NSLayoutConstraint activateConstraints:@[
    [stack.centerXAnchor constraintEqualToAnchor:_cover.centerXAnchor],
    [stack.centerYAnchor constraintEqualToAnchor:_cover.centerYAnchor],
    [stack.widthAnchor constraintLessThanOrEqualToConstant:FFGateWidth],
    wide,
    [_run.heightAnchor constraintEqualToConstant:FFRunHeight],
  ]];
}

- (void)update {
  UIViewController *root = _root;
  if (root == nil) {
    return;
  }
  FFStore *store = [FFStore shared];
  FFListStatus *stock = [store statusOfList:FFListStock];
  FFListStatus *cydia = [store statusOfList:FFListCydia];
  BOOL known = [store hasRead] && stock != nil && cydia != nil;
  NSUserDefaults *kept = [NSUserDefaults standardUserDefaults];
  if (known && [kept boolForKey:FFOnboardedKey] != [store isOnboarded]) {
    [kept setBool:[store isOnboarded] forKey:FFOnboardedKey];
  }
  if (known ? [store isOnboarded] : [kept boolForKey:FFOnboardedKey]) {
    [_cover removeFromSuperview];
    return;
  }
  if (_cover == nil) {
    [self build];
  }
  if (_cover.superview != root.view) {
    _cover.frame = root.view.bounds;
    [root.view addSubview:_cover];
  } else {
    [root.view bringSubviewToFront:_cover];
  }
  BOOL needed = known && (stock.total.present > 0 || cydia.total.present > 0 ||
                          [store pendingPatches].count > 0);
  _stock.text = [@"Stock apps and services: " stringByAppendingString:FFCleanupSummary()];
  _cydia.text = [@"Cydia: " stringByAppendingString:FFCydiaSummary()];
  _patches.text = [@"Patches: " stringByAppendingString:FFPatchesSummary()];
  _rows.hidden = !known;
  _run.hidden = !needed || FFOnboardingIsLive(store.onboarding);
  NSString *note = nil;
  if (!known) {
    note = @"Checking";
  } else if (!needed) {
    note = @"Restart this device to finish onboarding";
  }
  _note.text = note;
  _note.hidden = note == nil;
}

- (void)tell:(NSString *)title message:(NSString *)message {
  UIAlertController *alert =
    [UIAlertController alertControllerWithTitle:title
                                        message:message
                                 preferredStyle:UIAlertControllerStyleAlert];
  [alert addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleCancel handler:nil]];
  [_root presentViewController:alert animated:YES completion:nil];
}

- (void)askToRun {
  FFStore *store = [FFStore shared];
  NSUInteger stock = [store statusOfList:FFListStock].total.present;
  NSUInteger cydia = [store statusOfList:FFListCydia].total.present;
  NSUInteger upgrades = [store pendingPatches].count;
  if (stock + cydia + upgrades == 0 || FFOnboardingIsLive(store.onboarding)) {
    return;
  }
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
  __weak FFOnboardingGate *weak = self;
  [alert addAction:[UIAlertAction actionWithTitle:@"Cancel"
                                            style:UIAlertActionStyleCancel
                                          handler:nil]];
  [alert addAction:[UIAlertAction actionWithTitle:@"Run"
                                            style:UIAlertActionStyleDestructive
                                          handler:^(UIAlertAction *action) {
                                            [weak run];
                                          }]];
  [_root presentViewController:alert animated:YES completion:nil];
}

- (void)run {
  NSDate *asked = [NSDate date];
  if (FFSendRequest(FFListOnboarding, FFVerbRun, @[]) == nil) {
    [self tell:@"Onboarding did not start" message:@"The request could not be written."];
    return;
  }
  [FFOnboardingController showAfterAsking:asked];
}

@end
