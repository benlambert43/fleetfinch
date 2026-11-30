#import "FFPlaceholderController.h"

@implementation FFPlaceholderController

- (instancetype)initWithTitle:(NSString *)title {
  self = [super init];
  if (self) {
    self.title = title;
  }
  return self;
}

- (NSArray<FFSection *> *)buildSections {
  return @[
    [FFSection sectionWithTitle:nil
                           rows:@[ [FFRow rowWithTitle:@"Status" detail:@"Coming soon"] ]
                         footer:nil],
  ];
}

@end
