#import <UIKit/UIKit.h>

@class FFRow;
@class FFSection;

@interface FFChartCell : UITableViewCell

+ (CGFloat)heightOf:(FFRow *)row in:(FFSection *)section width:(CGFloat)width;
- (void)show:(FFRow *)row in:(FFSection *)section;

@end
