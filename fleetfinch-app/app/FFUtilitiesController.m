#import "FFUtilitiesController.h"

#import "FFCleanupController.h"
#import "FFCydiaController.h"
#import "FFPatchesController.h"
#import "FFStore.h"

@implementation FFUtilitiesController

- (void)viewDidAppear:(BOOL)animated {
  [super viewDidAppear:animated];
  [[FFStore shared] refresh];
}

- (NSArray<FFSection *> *)buildSections {
  __weak FFUtilitiesController *weak = self;
  return @[
    [FFSection sectionWithTitle:@"Progress"
                           rows:@[
                             [FFRow rowWithTitle:@"Stock apps and services"
                                          detail:FFCleanupSummary()],
                             [FFRow rowWithTitle:@"Cydia" detail:FFCydiaSummary()],
                             [FFRow rowWithTitle:@"Patches" detail:@"Not checked"],
                           ]
                         footer:@"This will sum up what Fleet Finch has removed, patched and "
                                @"installed on this device, and what is left to do."],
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
