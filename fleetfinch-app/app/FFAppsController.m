#import "FFAppsController.h"

#import "FFStore.h"

@implementation FFAppsController

- (void)viewDidAppear:(BOOL)animated {
  [super viewDidAppear:animated];
  [[FFStore shared] refresh];
}

- (NSArray<FFSection *> *)buildSections {
  FFStore *store = [FFStore shared];
  if (![store isOnboarded]) {
    NSString *state = [store hasRead] ? @"Not finished" : @"Checking";
    return @[
      [FFSection sectionWithTitle:@"Apps"
                             rows:@[ [FFRow rowWithTitle:@"Onboarding" detail:state] ]
                           footer:nil],
    ];
  }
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
