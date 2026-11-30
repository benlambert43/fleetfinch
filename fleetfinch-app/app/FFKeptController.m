#import "FFKeptController.h"

#import "FFCleanup.h"
#import "FFStore.h"

@implementation FFKeptController {
  FFLiftedComponent *_component;
}

- (instancetype)initWithComponent:(FFLiftedComponent *)component {
  self = [super init];
  if (self) {
    _component = component;
    self.title = component.title;
  }
  return self;
}

- (FFSection *)packageSection {
  FFStore *store = [FFStore shared];
  NSDictionary *recorded = [store packagesOfComponent:_component.identifier];
  NSMutableArray<FFRow *> *rows = [NSMutableArray new];
  for (NSString *package in _component.packages) {
    NSString *version = [recorded isKindOfClass:[NSDictionary class]] ? recorded[package] : nil;
    [rows addObject:[FFRow rowWithTitle:package
                                 detail:[version isKindOfClass:[NSString class]] ? version : nil]];
  }
  NSDate *lifted = store.liftedAt;
  NSString *since = lifted != nil
    ? [NSString stringWithFormat:@"Fleet Finch has kept it itself since %@.", FFFormatDay(lifted)]
    : @"These are still Cydia's packages.";
  return [FFSection sectionWithTitle:@"Came as" rows:rows footer:since];
}

- (NSArray<FFSection *> *)buildSections {
  FFStore *store = [FFStore shared];
  NSMutableArray<FFRow *> *rows = [NSMutableArray new];
  for (NSString *path in _component.paths) {
    [rows addObject:[FFRow rowWithTitle:path
                                 detail:[store isMissing:path] ? @"Missing" : @"Here"]];
  }
  return @[
    [self packageSection],
    [FFSection sectionWithTitle:@"What Is in It" rows:rows footer:nil],
  ];
}

@end
