#import "FFAppsController.h"

@implementation FFAppsController

- (NSArray<FFSection *> *)buildSections {
  return @[
    [FFSection sectionWithTitle:@"Browse"
                           rows:@[
                             [FFRow placeholderWithTitle:@"Apps"],
                             [FFRow placeholderWithTitle:@"Tools"],
                             [FFRow placeholderWithTitle:@"Extensions"],
                           ]
                         footer:nil],
    [FFSection sectionWithTitle:@"On This Device"
                           rows:@[ [FFRow placeholderWithTitle:@"Installed"] ]
                         footer:nil],
  ];
}

@end
