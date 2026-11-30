#import "FFSettingsController.h"

@implementation FFSettingsController

- (NSArray<FFSection *> *)buildSections {
  NSDictionary *info = [NSBundle mainBundle].infoDictionary;
  return @[
    [FFSection sectionWithTitle:@"Device"
                           rows:@[ [FFRow placeholderWithTitle:@"More Settings"] ]
                         footer:nil],
    [FFSection sectionWithTitle:@"About"
                           rows:@[
                             [FFRow rowWithTitle:@"Version"
                                          detail:info[@"CFBundleShortVersionString"]],
                             [FFRow rowWithTitle:@"Build" detail:info[@"CFBundleVersion"]],
                           ]
                         footer:nil],
  ];
}

@end
