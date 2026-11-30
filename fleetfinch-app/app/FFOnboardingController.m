#import "FFOnboardingController.h"

#import <QuartzCore/QuartzCore.h>

#import "FFCleanup.h"
#import "FFOnboarding.h"
#import "FFPatches.h"
#import "FFStore.h"
#import "FFTheme.h"

static NSString *const FFStayMessage = @"Please stay on this page until onboarding is complete";
static NSString *const FFMonoFont = @"Menlo-Regular";
static NSString *const FFMonoBoldFont = @"Menlo-Bold";
static NSString *const FFOwnLine = @"Onboarding";
static NSString *const FFStoppedLine = @"Onboarding stopped";
static const NSTimeInterval FFHelperPatience = 30;
static const NSTimeInterval FFLookEvery = 2;
static const NSTimeInterval FFPresentRetry = 0.1;
static const NSUInteger FFLogKeep = 400;
static const NSUInteger FFLogSlack = 100;
static const unsigned long long FFLogTail = 131072;
static const NSUInteger FFStampLength = 11;
static const NSUInteger FFTimeLength = 5;
static const NSUInteger FFKeptHeights = 500;
static const CGFloat FFNarrow = 500;
static const CGFloat FFEdgeLeast = 16;
static const CGFloat FFTop = 20;
static const CGFloat FFIconSize = 20;
static const CGFloat FFIconGap = 10;
static const CGFloat FFIconLine = 1.5;
static const CGFloat FFMarkLine = 2;
static const CGFloat FFLineGap = 2;
static const CGFloat FFStepGap = 14;
static const CGFloat FFBarGap = 6;
static const CGFloat FFBarHeight = 2;
static const CGFloat FFLogGap = 22;
static const CGFloat FFLogTitleGap = 6;
static const CGFloat FFLogLeast = 160;
static const CGFloat FFLogCorner = 8;
static const CGFloat FFLogInset = 8;
static const CGFloat FFLogShade = 0.96;
static const CGFloat FFLogEdgeShade = 0.82;
static const CGFloat FFBannerPad = 10;

static __weak FFOnboardingController *FFShown;

static BOOL FFIsNarrow(void) {
  CGSize screen = [UIScreen mainScreen].bounds.size;
  return MIN(screen.width, screen.height) < FFNarrow;
}

static UIFont *FFFont(CGFloat size, CGFloat weight) {
  static NSMutableDictionary<NSString *, UIFont *> *fonts;
  if (fonts == nil) {
    fonts = [NSMutableDictionary new];
  }
  NSString *key = [NSString stringWithFormat:@"%.1f %.2f", size, weight];
  UIFont *font = fonts[key];
  if (font == nil) {
    font = [UIFont systemFontOfSize:size weight:weight];
    fonts[key] = font;
  }
  return font;
}

static UIFont *FFMono(CGFloat size, BOOL bold) {
  UIFont *font = [UIFont fontWithName:bold ? FFMonoBoldFont : FFMonoFont size:size];
  return font ?: [UIFont systemFontOfSize:size];
}

static CGFloat FFTextHeight(NSString *text, UIFont *font, CGFloat width) {
  static NSMutableDictionary<NSString *, NSNumber *> *heights;
  if (text.length == 0 || width <= 0) {
    return 0;
  }
  if (heights == nil || heights.count > FFKeptHeights) {
    heights = [NSMutableDictionary new];
  }
  NSString *key =
    [NSString stringWithFormat:@"%@ %.1f %.1f %@", font.fontName, font.pointSize, width, text];
  NSNumber *known = heights[key];
  if (known != nil) {
    return (CGFloat)known.doubleValue;
  }
  CGRect box = [text boundingRectWithSize:CGSizeMake(width, CGFLOAT_MAX)
                                  options:NSStringDrawingUsesLineFragmentOrigin
                               attributes:@{NSFontAttributeName : font}
                                  context:nil];
  CGFloat height = ceil(box.size.height);
  heights[key] = @(height);
  return height;
}

static UIImage *FFStepIcon(NSString *state) {
  static NSMutableDictionary<NSString *, UIImage *> *icons;
  if (icons == nil) {
    icons = [NSMutableDictionary new];
  }
  UIImage *icon = icons[state];
  if (icon != nil) {
    return icon;
  }
  CGRect box = CGRectMake(0, 0, FFIconSize, FFIconSize);
  CGRect ring = CGRectInset(box, FFIconLine, FFIconLine);
  UIGraphicsBeginImageContextWithOptions(box.size, NO, 0);
  if ([state isEqual:FFStepDone] || [state isEqual:FFStepFailed]) {
    BOOL done = [state isEqual:FFStepDone];
    [done ? FFTintColor() : FFWarningColor() setFill];
    [[UIBezierPath bezierPathWithOvalInRect:ring] fill];
    [[UIColor whiteColor] set];
    UIBezierPath *mark = [UIBezierPath bezierPath];
    mark.lineWidth = FFMarkLine;
    mark.lineCapStyle = kCGLineCapRound;
    mark.lineJoinStyle = kCGLineJoinRound;
    if (done) {
      [mark moveToPoint:CGPointMake(6, 10.5)];
      [mark addLineToPoint:CGPointMake(9, 13.5)];
      [mark addLineToPoint:CGPointMake(14.5, 7)];
      [mark stroke];
    } else {
      [mark moveToPoint:CGPointMake(10, 5.5)];
      [mark addLineToPoint:CGPointMake(10, 11)];
      [mark stroke];
      [[UIBezierPath bezierPathWithOvalInRect:CGRectMake(8.75, 13, 2.5, 2.5)] fill];
    }
  } else {
    [FFMutedColor() setStroke];
    UIBezierPath *circle = [UIBezierPath bezierPathWithOvalInRect:ring];
    circle.lineWidth = FFIconLine;
    [circle stroke];
  }
  icon = UIGraphicsGetImageFromCurrentImageContext();
  UIGraphicsEndImageContext();
  icons[state] = icon;
  return icon;
}

static NSString *FFDayOf(id date) {
  return [date isKindOfClass:[NSDate class]] ? FFFormatDay(date) : nil;
}

static NSString *FFShortLine(NSString *line) {
  if (line.length > FFStampLength && [line characterAtIndex:4] == '-' &&
      [line characterAtIndex:FFStampLength - 1] == ' ') {
    return [line substringFromIndex:FFStampLength];
  }
  return line;
}

@interface FFLogReader : NSObject

- (NSArray<NSString *> *)linesFrom:(unsigned long long)from fresh:(BOOL *)fresh;

@end

@implementation FFLogReader {
  BOOL _started;
  unsigned long long _from;
  unsigned long long _read;
}

- (NSArray<NSString *> *)linesFrom:(unsigned long long)from fresh:(BOOL *)fresh {
  *fresh = !_started || from != _from;
  if (*fresh) {
    _started = YES;
    _from = from;
    _read = from;
  }
  NSFileHandle *file = [NSFileHandle fileHandleForReadingAtPath:FFLogPath];
  if (file == nil) {
    return @[];
  }
  unsigned long long end = [file seekToEndOfFile];
  BOOL cut = NO;
  if (end < _read) {
    _read = end;
  }
  if (*fresh && end - _read > FFLogTail) {
    _read = end - FFLogTail;
    cut = YES;
  }
  [file seekToFileOffset:_read];
  NSData *data = [file readDataOfLength:(NSUInteger)(end - _read)];
  [file closeFile];
  const char *bytes = data.bytes;
  NSUInteger first = 0;
  NSUInteger last = data.length;
  while (last > 0 && bytes[last - 1] != '\n') {
    last--;
  }
  if (cut) {
    while (first < last && bytes[first] != '\n') {
      first++;
    }
    first = MIN(first + 1, last);
  }
  _read += last;
  if (last <= first) {
    return @[];
  }
  NSString *text = [[NSString alloc] initWithBytes:bytes + first
                                            length:last - first - 1
                                          encoding:NSUTF8StringEncoding];
  return text != nil ? [text componentsSeparatedByString:@"\n"] : @[];
}

@end

@interface FFStepView : UIView

- (void)useTitleFont:(UIFont *)title detailFont:(UIFont *)detail;
- (void)showState:(NSString *)state
            title:(NSString *)title
           detail:(NSString *)detail
         fraction:(float)fraction;
- (CGFloat)arrangeFor:(CGFloat)width apply:(BOOL)apply;

@end

@implementation FFStepView {
  UIImageView *_icon;
  UIActivityIndicatorView *_spinner;
  UILabel *_title;
  UILabel *_detail;
  UIProgressView *_bar;
}

- (instancetype)initWithFrame:(CGRect)frame {
  self = [super initWithFrame:frame];
  if (self) {
    _icon = [[UIImageView alloc] initWithFrame:CGRectMake(0, 0, FFIconSize, FFIconSize)];
    _spinner = [[UIActivityIndicatorView alloc]
      initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleGray];
    _spinner.color = FFTintColor();
    _title = [UILabel new];
    _title.numberOfLines = 0;
    _detail = [UILabel new];
    _detail.numberOfLines = 0;
    _bar = [[UIProgressView alloc] initWithProgressViewStyle:UIProgressViewStyleDefault];
    _bar.hidden = YES;
    for (UIView *view in @[ _icon, _spinner, _title, _detail, _bar ]) {
      [self addSubview:view];
    }
  }
  return self;
}

- (void)useTitleFont:(UIFont *)title detailFont:(UIFont *)detail {
  _title.font = title;
  _detail.font = detail;
}

- (void)showState:(NSString *)state
            title:(NSString *)title
           detail:(NSString *)detail
         fraction:(float)fraction {
  BOOL running = [state isEqual:FFStepRunning];
  _icon.image = running ? nil : FFStepIcon(state);
  if (running) {
    [_spinner startAnimating];
  } else {
    [_spinner stopAnimating];
  }
  _title.text = title;
  _detail.text = detail;
  _detail.textColor = [state isEqual:FFStepFailed] ? FFWarningColor() : FFMutedColor();
  BOOL shown = !_bar.hidden;
  _bar.hidden = fraction < 0;
  if (fraction >= 0) {
    [_bar setProgress:fraction animated:shown];
  }
  [self setNeedsLayout];
}

- (CGFloat)arrangeFor:(CGFloat)width apply:(BOOL)apply {
  CGFloat x = FFIconSize + FFIconGap;
  CGFloat text = MAX(0, width - x);
  CGFloat line = ceil(_title.font.lineHeight);
  CGFloat iconTop = MAX(0, floor((line - FFIconSize) / 2));
  CGFloat titleHeight = MAX(line, FFTextHeight(_title.text, _title.font, text));
  CGFloat y = titleHeight;
  CGFloat detailHeight = FFTextHeight(_detail.text, _detail.font, text);
  if (apply) {
    _icon.frame = CGRectMake(0, iconTop, FFIconSize, FFIconSize);
    _spinner.center = _icon.center;
    _title.frame = CGRectMake(x, 0, text, titleHeight);
    _detail.frame = CGRectMake(x, y + FFLineGap, text, detailHeight);
  }
  if (detailHeight > 0) {
    y += FFLineGap + detailHeight;
  }
  if (apply) {
    _bar.frame = CGRectMake(x, y + FFBarGap, text, FFBarHeight);
  }
  if (!_bar.hidden) {
    y += FFBarGap + FFBarHeight;
  }
  return MAX(y, iconTop + FFIconSize);
}

- (void)layoutSubviews {
  [super layoutSubviews];
  [self arrangeFor:self.bounds.size.width apply:YES];
}

@end

@implementation FFOnboardingController {
  NSDate *_asked;
  NSDictionary *_record;
  BOOL _locked;
  BOOL _readingLog;
  NSUInteger _lines;
  dispatch_source_t _timer;
  dispatch_queue_t _reading;
  FFLogReader *_reader;
  UIFont *_logFont;
  UIFont *_logBoldFont;
  UIView *_topBanner;
  UIView *_bottomBanner;
  UILabel *_topMessage;
  UILabel *_bottomMessage;
  UIScrollView *_page;
  UILabel *_state;
  NSMutableArray<FFStepView *> *_steps;
  UILabel *_logTitle;
  UITextView *_log;
}

+ (void)present:(FFOnboardingController *)page {
  UIViewController *root = [UIApplication sharedApplication].delegate.window.rootViewController;
  UIViewController *presented = root.presentedViewController;
  if (root == nil || presented.isBeingDismissed || presented.isBeingPresented) {
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(FFPresentRetry * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
                     [self present:page];
                   });
    return;
  }
  UINavigationController *navigation =
    [[UINavigationController alloc] initWithRootViewController:page];
  navigation.modalPresentationStyle = UIModalPresentationFullScreen;
  if (presented != nil) {
    [root dismissViewControllerAnimated:NO
                             completion:^{
                               [root presentViewController:navigation animated:YES completion:nil];
                             }];
  } else {
    [root presentViewController:navigation animated:YES completion:nil];
  }
}

+ (void)showAfterAsking:(NSDate *)asked {
  FFOnboardingController *page = FFShown;
  if (page != nil) {
    page->_asked = asked;
    [page update];
    return;
  }
  page = [[self alloc] initWithAsked:asked record:[FFStore shared].onboarding];
  FFShown = page;
  [self present:page];
}

+ (void)showIfLive:(NSDictionary *)record {
  if (FFShown != nil || !FFOnboardingIsLive(record)) {
    return;
  }
  FFOnboardingController *page = [[self alloc] initWithAsked:nil record:record];
  FFShown = page;
  [self present:page];
}

- (instancetype)initWithAsked:(NSDate *)asked record:(NSDictionary *)record {
  self = [super initWithNibName:nil bundle:nil];
  if (self) {
    _asked = asked;
    _record = record ?: @{};
    _steps = [NSMutableArray new];
    _reader = [FFLogReader new];
    _reading = dispatch_queue_create(
      "com.fleetfinch.app.onboarding.log",
      dispatch_queue_attr_make_with_qos_class(DISPATCH_QUEUE_SERIAL, QOS_CLASS_UTILITY, 0));
    self.title = @"Onboarding";
  }
  return self;
}

- (void)dealloc {
  if (_timer != nil) {
    dispatch_source_cancel(_timer);
  }
  [[NSNotificationCenter defaultCenter] removeObserver:self];
  if (_locked) {
    [[UIApplication sharedApplication] endIgnoringInteractionEvents];
    [UIApplication sharedApplication].idleTimerDisabled = NO;
  }
}

- (UIView *)bannerWithLabel:(UILabel **)label {
  UIView *banner = [UIView new];
  banner.backgroundColor = FFTintColor();
  banner.hidden = YES;
  UILabel *message = [UILabel new];
  message.text = FFStayMessage;
  message.textColor = [UIColor whiteColor];
  message.textAlignment = NSTextAlignmentCenter;
  message.numberOfLines = 0;
  message.font = FFFont(FFIsNarrow() ? 13 : 15, UIFontWeightSemibold);
  [banner addSubview:message];
  *label = message;
  return banner;
}

- (void)viewDidLoad {
  [super viewDidLoad];
  BOOL narrow = FFIsNarrow();
  self.edgesForExtendedLayout = UIRectEdgeNone;
  self.automaticallyAdjustsScrollViewInsets = NO;
  self.view.backgroundColor = [UIColor whiteColor];
  _page = [UIScrollView new];
  _page.alwaysBounceVertical = NO;
  [self.view addSubview:_page];
  UILabel *top = nil;
  UILabel *bottom = nil;
  _topBanner = [self bannerWithLabel:&top];
  _bottomBanner = [self bannerWithLabel:&bottom];
  _topMessage = top;
  _bottomMessage = bottom;
  [self.view addSubview:_topBanner];
  [self.view addSubview:_bottomBanner];
  _state = [UILabel new];
  _state.numberOfLines = 0;
  _state.font = FFFont(narrow ? 13 : 15, UIFontWeightRegular);
  [_page addSubview:_state];
  _logTitle = [UILabel new];
  _logTitle.text = @"Log";
  _logTitle.textColor = FFMutedColor();
  _logTitle.font = FFFont(narrow ? 13 : 15, UIFontWeightRegular);
  [_page addSubview:_logTitle];
  _logFont = FFMono(narrow ? 10 : 12, NO);
  _logBoldFont = FFMono(narrow ? 10 : 12, YES);
  _log = [UITextView new];
  _log.editable = NO;
  _log.font = _logFont;
  _log.backgroundColor = [UIColor colorWithWhite:FFLogShade alpha:1];
  _log.textContainerInset = UIEdgeInsetsMake(FFLogInset, FFLogInset, FFLogInset, FFLogInset);
  _log.layoutManager.allowsNonContiguousLayout = NO;
  _log.layer.cornerRadius = FFLogCorner;
  _log.layer.borderWidth = 1 / [UIScreen mainScreen].scale;
  _log.layer.borderColor = [UIColor colorWithWhite:FFLogEdgeShade alpha:1].CGColor;
  [_page addSubview:_log];
  [[NSNotificationCenter defaultCenter] addObserver:self
                                           selector:@selector(update)
                                               name:FFStoreChanged
                                             object:nil];
  __weak FFOnboardingController *weak = self;
  _timer = dispatch_source_create(DISPATCH_SOURCE_TYPE_TIMER, 0, 0, dispatch_get_main_queue());
  dispatch_source_set_timer(_timer,
                            dispatch_time(DISPATCH_TIME_NOW, (int64_t)(FFLookEvery * NSEC_PER_SEC)),
                            (uint64_t)(FFLookEvery * NSEC_PER_SEC), NSEC_PER_SEC / 10);
  dispatch_source_set_event_handler(_timer, ^{
    [weak update];
  });
  dispatch_resume(_timer);
  [self update];
}

- (void)lock:(BOOL)locked {
  if (locked != _locked) {
    _locked = locked;
    UIApplication *application = [UIApplication sharedApplication];
    if (locked) {
      [application beginIgnoringInteractionEvents];
    } else {
      [application endIgnoringInteractionEvents];
    }
    application.idleTimerDisabled = locked;
  }
  _topBanner.hidden = !locked;
  _bottomBanner.hidden = !locked;
  if ((self.navigationItem.rightBarButtonItem == nil) != locked) {
    self.navigationItem.rightBarButtonItem =
      locked ? nil
             : [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemDone
                                                             target:self
                                                             action:@selector(close)];
  }
}

- (void)close {
  [self.navigationController dismissViewControllerAnimated:YES completion:nil];
  [[FFStore shared] refresh];
}

- (NSString *)detailOf:(NSDictionary *)step live:(BOOL)live fraction:(float *)fraction {
  NSString *detail = [step[@"detail"] isKindOfClass:[NSString class]] ? step[@"detail"] : nil;
  *fraction = -1;
  if (!live || ![step[@"state"] isEqual:FFStepRunning]) {
    return detail;
  }
  NSDictionary *progress = [FFStore shared].progress;
  if (![progress[@"running"] boolValue]) {
    return detail ?: @"Starting";
  }
  NSUInteger done = [progress[@"done"] isKindOfClass:[NSNumber class]]
                      ? [progress[@"done"] unsignedIntegerValue]
                      : 0;
  NSUInteger total = [progress[@"total"] isKindOfClass:[NSNumber class]]
                       ? [progress[@"total"] unsignedIntegerValue]
                       : 0;
  NSString *current =
    [progress[@"current"] isKindOfClass:[NSString class]] ? progress[@"current"] : @"";
  *fraction = total > 0 ? MIN(1.0f, (float)done / (float)total) : 0;
  if ([progress[@"list"] isEqual:FFListPatches]) {
    return [NSString stringWithFormat:@"%@ %@, %lu of %lu",
                                      [progress[@"verb"] isEqual:FFVerbInstall] ? @"Installing"
                                                                                : @"Putting back",
                                      current, (unsigned long)MIN(done + 1, total),
                                      (unsigned long)total];
  }
  return [NSString stringWithFormat:@"%@ %lu of %lu: %@",
                                    [progress[@"verb"] isEqual:FFVerbRemove] ? @"Removing"
                                                                             : @"Putting back",
                                    (unsigned long)done, (unsigned long)total, current];
}

- (void)update {
  NSDictionary *stored = [FFStore shared].onboarding;
  if (stored != nil) {
    _record = stored;
  }
  NSDictionary *record = _record;
  BOOL took = FFOnboardingTook(record, _asked);
  BOOL live = took && (FFOnboardingIsLive(record) || FFOnboardingIsRestarting(record));
  BOOL waiting = !took && -_asked.timeIntervalSinceNow < FFHelperPatience;
  [self lock:live || waiting];
  NSString *said = nil;
  UIColor *ink = FFMutedColor();
  if (waiting) {
    said = @"Waiting for the helper";
  } else if (!took) {
    said = @"The helper did not answer. Restart the device and try again.";
    ink = FFWarningColor();
  } else if (live) {
    said = [NSString stringWithFormat:@"Running since %@", FFDayOf(record[@"started"]) ?: @""];
  } else if ([record[@"running"] boolValue]) {
    said = @"The helper stopped before onboarding was complete. Run onboarding again to go on "
           @"from there.";
    ink = FFWarningColor();
  } else if ([record[@"failed"] boolValue]) {
    said = [NSString stringWithFormat:@"Stopped %@", FFDayOf(record[@"finished"]) ?: @""];
    ink = FFWarningColor();
  } else {
    said = [NSString stringWithFormat:@"Complete %@", FFDayOf(record[@"finished"]) ?: @""];
    ink = [UIColor blackColor];
  }
  _state.text = said;
  _state.textColor = ink;
  NSArray<NSDictionary *> *steps = took ? FFOnboardingSteps(record) : @[];
  BOOL narrow = FFIsNarrow();
  while (_steps.count < steps.count) {
    FFStepView *view = [FFStepView new];
    [view useTitleFont:FFFont(narrow ? 15 : 17, UIFontWeightRegular)
            detailFont:FFFont(narrow ? 13 : 15, UIFontWeightRegular)];
    [_page addSubview:view];
    [_steps addObject:view];
  }
  for (NSUInteger index = 0; index < _steps.count; index++) {
    FFStepView *view = _steps[index];
    view.hidden = index >= steps.count;
    if (view.hidden) {
      continue;
    }
    NSDictionary *step = steps[index];
    NSString *state = [step[@"state"] isKindOfClass:[NSString class]] ? step[@"state"]
                                                                       : FFStepPending;
    if (!live && [state isEqual:FFStepRunning]) {
      state = FFStepFailed;
    }
    float fraction = -1;
    NSString *detail = [self detailOf:step live:live fraction:&fraction];
    [view showState:state title:[step[@"title"] description] detail:detail fraction:fraction];
  }
  [self.view setNeedsLayout];
  if (took) {
    [self readLog];
  }
}

- (void)readLog {
  NSNumber *from = _record[@"log"];
  if (![from isKindOfClass:[NSNumber class]] || _readingLog) {
    return;
  }
  _readingLog = YES;
  FFLogReader *reader = _reader;
  unsigned long long start = from.unsignedLongLongValue;
  __weak FFOnboardingController *weak = self;
  dispatch_async(_reading, ^{
    BOOL fresh = NO;
    NSArray<NSString *> *lines = [reader linesFrom:start fresh:&fresh];
    dispatch_async(dispatch_get_main_queue(), ^{
      FFOnboardingController *page = weak;
      if (page != nil) {
        page->_readingLog = NO;
        [page addLines:lines fresh:fresh];
      }
    });
  });
}

- (BOOL)logIsAtEnd {
  return _log.contentOffset.y >= _log.contentSize.height - _log.bounds.size.height - 1;
}

- (void)logToEnd {
  [_log layoutIfNeeded];
  CGFloat end = MAX(0, _log.contentSize.height - _log.bounds.size.height);
  if (fabs(_log.contentOffset.y - end) >= 1) {
    [_log setContentOffset:CGPointMake(0, end) animated:NO];
  }
}

- (void)addLines:(NSArray<NSString *> *)lines fresh:(BOOL)fresh {
  NSTextStorage *storage = _log.textStorage;
  BOOL follow = _locked || [self logIsAtEnd];
  if (fresh && storage.length > 0) {
    [storage deleteCharactersInRange:NSMakeRange(0, storage.length)];
    _lines = 0;
  }
  if (lines.count == 0) {
    return;
  }
  NSMutableAttributedString *added = [NSMutableAttributedString new];
  for (NSString *line in lines) {
    NSString *shown = FFShortLine(line);
    NSString *said = shown.length > FFTimeLength + 1 ? [shown substringFromIndex:FFTimeLength + 1]
                                                     : shown;
    NSDictionary *look = @{
      NSFontAttributeName : [said hasPrefix:FFOwnLine] ? _logBoldFont : _logFont,
      NSForegroundColorAttributeName : [said hasPrefix:FFStoppedLine] ? FFWarningColor()
                                                                      : [UIColor blackColor],
    };
    NSString *text = storage.length + added.length > 0 ? [@"\n" stringByAppendingString:shown]
                                                       : shown;
    [added appendAttributedString:[[NSAttributedString alloc] initWithString:text
                                                                  attributes:look]];
  }
  [storage beginEditing];
  [storage appendAttributedString:added];
  _lines += lines.count;
  if (_lines > FFLogKeep + FFLogSlack) {
    NSString *text = storage.string;
    NSUInteger drop = _lines - FFLogKeep;
    NSUInteger cut = 0;
    while (drop > 0 && cut < text.length) {
      NSRange next = [text rangeOfString:@"\n"
                                 options:NSLiteralSearch
                                   range:NSMakeRange(cut, text.length - cut)];
      if (next.location == NSNotFound) {
        break;
      }
      cut = NSMaxRange(next);
      drop--;
    }
    [storage deleteCharactersInRange:NSMakeRange(0, cut)];
    _lines = FFLogKeep + drop;
  }
  [storage endEditing];
  if (follow) {
    [self logToEnd];
  }
}

- (void)viewDidLayoutSubviews {
  [super viewDidLayoutSubviews];
  CGRect bounds = self.view.bounds;
  CGRect readable = self.view.readableContentGuide.layoutFrame;
  CGFloat x = MAX(FFEdgeLeast, CGRectGetMinX(readable));
  CGFloat width = MIN(CGRectGetMaxX(readable), bounds.size.width - FFEdgeLeast) - x;
  if (width <= 0) {
    x = FFEdgeLeast;
    width = bounds.size.width - 2 * FFEdgeLeast;
  }
  CGFloat top = 0;
  CGFloat bottom = bounds.size.height;
  if (!_topBanner.hidden) {
    CGFloat height = FFTextHeight(FFStayMessage, _topMessage.font, width);
    CGFloat banner = height + 2 * FFBannerPad;
    _topBanner.frame = CGRectMake(0, 0, bounds.size.width, banner);
    _bottomBanner.frame = CGRectMake(0, bounds.size.height - banner, bounds.size.width, banner);
    _topMessage.frame = CGRectMake(x, FFBannerPad, width, height);
    _bottomMessage.frame = CGRectMake(x, FFBannerPad, width, height);
    top = banner;
    bottom -= banner;
  }
  BOOL follow = _locked || [self logIsAtEnd];
  _page.frame = CGRectMake(0, top, bounds.size.width, bottom - top);
  CGFloat y = FFTop;
  CGFloat stateHeight = FFTextHeight(_state.text, _state.font, width);
  _state.frame = CGRectMake(x, y, width, stateHeight);
  y += stateHeight + FFStepGap;
  for (FFStepView *step in _steps) {
    if (step.hidden) {
      continue;
    }
    CGFloat height = [step arrangeFor:width apply:NO];
    step.frame = CGRectMake(x, y, width, height);
    y += height + FFStepGap;
  }
  y += FFLogGap - FFStepGap;
  CGFloat titleHeight = ceil(_logTitle.font.lineHeight);
  _logTitle.frame = CGRectMake(x, y, width, titleHeight);
  y += titleHeight + FFLogTitleGap;
  CGFloat logHeight = MAX(FFLogLeast, _page.bounds.size.height - y - FFTop);
  _log.frame = CGRectMake(x, y, width, logHeight);
  _page.contentSize = CGSizeMake(bounds.size.width, y + logHeight + FFTop);
  if (follow) {
    [self logToEnd];
  }
}

@end
