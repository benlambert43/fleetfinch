#import "FFChartCell.h"

#import "FFListController.h"
#import "FFTheme.h"

static const CGFloat FFReadableWidth = 672;
static const CGFloat FFRoomyWidth = 500;
static const CGFloat FFEdge = 15;
static const CGFloat FFLeastHeight = 44;
static const CGFloat FFRoomyGap = 12;
static const CGFloat FFTightGap = 4;
static const CGFloat FFRoomyPadding = 12;
static const CGFloat FFTightPadding = 8;
static const CGFloat FFRoomyTextSize = 15;
static const CGFloat FFTightTextSize = 11;
static const CGFloat FFRoomyHeadingSize = 12;
static const CGFloat FFTightHeadingSize = 10;

static CGFloat FFInset(CGFloat width) {
  return MAX(FFEdge, floor((width - FFReadableWidth) / 2));
}

static BOOL FFIsRoomy(CGFloat width) {
  return width - 2 * FFInset(width) >= FFRoomyWidth;
}

static CGFloat FFGap(CGFloat width) {
  return FFIsRoomy(width) ? FFRoomyGap : FFTightGap;
}

static NSArray<NSNumber *> *FFWidths(FFSection *section, CGFloat width) {
  return FFIsRoomy(width) || section.narrowWidths == nil ? section.widths : section.narrowWidths;
}

static UIFont *FFFont(FFRow *row, NSUInteger column, CGFloat width) {
  static UIFont *fonts[2][3];
  static dispatch_once_t once;
  dispatch_once(&once, ^{
    const CGFloat heading[] = {FFTightHeadingSize, FFRoomyHeadingSize};
    const CGFloat text[] = {FFTightTextSize, FFRoomyTextSize};
    const CGFloat marked[] = {UIFontWeightMedium, UIFontWeightSemibold};
    for (int roomy = 0; roomy < 2; roomy++) {
      fonts[roomy][0] = [UIFont systemFontOfSize:heading[roomy] weight:UIFontWeightSemibold];
      fonts[roomy][1] = [UIFont systemFontOfSize:text[roomy] weight:UIFontWeightRegular];
      fonts[roomy][2] = [UIFont systemFontOfSize:text[roomy] weight:marked[roomy]];
    }
  });
  int kind = row.heading ? 0 : ([row.marked containsIndex:column] ? 2 : 1);
  return fonts[FFIsRoomy(width) ? 1 : 0][kind];
}

static CGFloat FFShare(NSArray<NSNumber *> *widths, NSUInteger column, NSUInteger count) {
  double all = 0;
  for (NSUInteger index = 0; index < count; index++) {
    all += index < widths.count ? widths[index].doubleValue : 1;
  }
  double own = column < widths.count ? widths[column].doubleValue : 1;
  return all > 0 ? (CGFloat)(own / all) : 0;
}

static CGRect FFColumn(NSArray<NSNumber *> *widths, NSUInteger column, NSUInteger count,
                       CGFloat width) {
  CGFloat gap = FFGap(width);
  CGFloat room = width - 2 * FFInset(width) - gap * (count > 0 ? count - 1 : 0);
  CGFloat left = FFInset(width);
  for (NSUInteger index = 0; index < column; index++) {
    left += floor(room * FFShare(widths, index, count)) + gap;
  }
  return CGRectMake(left, 0, floor(room * FFShare(widths, column, count)), 0);
}

static CGFloat FFTextHeight(NSString *text, UIFont *font, CGFloat width) {
  static NSCache<NSString *, NSNumber *> *measured;
  static dispatch_once_t once;
  dispatch_once(&once, ^{
    measured = [NSCache new];
  });
  NSString *key = [NSString stringWithFormat:@"%p %.1f\n%@", font, width, text];
  NSNumber *height = [measured objectForKey:key];
  if (height == nil) {
    CGRect taken = [text boundingRectWithSize:CGSizeMake(width, CGFLOAT_MAX)
                                      options:NSStringDrawingUsesLineFragmentOrigin
                                   attributes:@{NSFontAttributeName : font}
                                      context:nil];
    height = @(ceil(taken.size.height));
    [measured setObject:height forKey:key];
  }
  return (CGFloat)height.doubleValue;
}

@implementation FFChartCell {
  NSMutableArray<UILabel *> *_labels;
  FFSection *_section;
  FFRow *_row;
}

+ (CGFloat)heightOf:(FFRow *)row in:(FFSection *)section width:(CGFloat)width {
  CGFloat tallest = 0;
  NSUInteger count = row.columns.count;
  NSArray<NSNumber *> *widths = FFWidths(section, width);
  for (NSUInteger column = 0; column < count; column++) {
    CGFloat room = FFColumn(widths, column, count, width).size.width;
    tallest = MAX(tallest, FFTextHeight(row.columns[column], FFFont(row, column, width), room));
  }
  CGFloat padding = FFIsRoomy(width) ? FFRoomyPadding : FFTightPadding;
  return MAX(FFLeastHeight, tallest + 2 * padding);
}

- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)identifier {
  self = [super initWithStyle:style reuseIdentifier:identifier];
  if (self) {
    _labels = [NSMutableArray new];
    self.selectionStyle = UITableViewCellSelectionStyleNone;
  }
  return self;
}

- (void)show:(FFRow *)row in:(FFSection *)section {
  _row = row;
  _section = section;
  NSUInteger count = row.columns.count;
  while (_labels.count > count) {
    [_labels.lastObject removeFromSuperview];
    [_labels removeLastObject];
  }
  while (_labels.count < count) {
    UILabel *label = [UILabel new];
    label.numberOfLines = 0;
    [self.contentView addSubview:label];
    [_labels addObject:label];
  }
  for (NSUInteger column = 0; column < count; column++) {
    UILabel *label = _labels[column];
    label.text = row.columns[column];
    if ([row.marked containsIndex:column] && !row.heading) {
      label.textColor = FFTintColor();
    } else {
      label.textColor = column == 0 && !row.heading ? [UIColor blackColor] : FFMutedColor();
    }
  }
  [self setNeedsLayout];
}

- (void)layoutSubviews {
  [super layoutSubviews];
  CGSize size = self.contentView.bounds.size;
  NSUInteger count = _labels.count;
  NSArray<NSNumber *> *widths = FFWidths(_section, size.width);
  CGFloat tallest = 0;
  for (NSUInteger column = 0; column < count; column++) {
    UILabel *label = _labels[column];
    CGRect frame = FFColumn(widths, column, count, size.width);
    label.font = FFFont(_row, column, size.width);
    frame.size.height = FFTextHeight(label.text ?: @"", label.font, frame.size.width);
    label.frame = frame;
    tallest = MAX(tallest, frame.size.height);
  }
  CGFloat top = floor((size.height - tallest) / 2);
  for (UILabel *label in _labels) {
    CGRect frame = label.frame;
    frame.origin.y = top;
    label.frame = frame;
  }
}

@end
