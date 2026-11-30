#import "FFKeptController.h"

#import <sys/stat.h>

#import "FFCleanup.h"

static BOOL FFIsHere(NSString *path) {
  struct stat info;
  return lstat(path.fileSystemRepresentation, &info) == 0 ||
         (errno != ENOENT && errno != ENOTDIR);
}

NSUInteger FFMissingCount(FFLiftedComponent *component) {
  NSUInteger missing = 0;
  for (NSString *path in component.paths) {
    missing += FFIsHere(path) ? 0 : 1;
  }
  return missing;
}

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

- (void)viewWillAppear:(BOOL)animated {
  [super viewWillAppear:animated];
  [self reload];
}

- (FFSection *)packageSection {
  NSDictionary *lift = FFReadLift();
  NSDictionary *recorded = lift[@"components"][_component.identifier][@"packages"];
  NSMutableArray<FFRow *> *rows = [NSMutableArray new];
  for (NSString *package in _component.packages) {
    NSString *version = [recorded isKindOfClass:[NSDictionary class]] ? recorded[package] : nil;
    [rows addObject:[FFRow rowWithTitle:package
                                 detail:[version isKindOfClass:[NSString class]] ? version : nil]];
  }
  NSDate *lifted = lift[@"at"];
  NSString *since = [lifted isKindOfClass:[NSDate class]]
    ? [NSString stringWithFormat:@" Fleet Finch has kept it itself since %@, and dpkg no "
                                 @"longer lists these packages.",
                                 FFFormatDay(lifted)]
    : @" These are still Cydia's packages. Fleet Finch takes them over when Cydia is removed.";
  return [FFSection sectionWithTitle:@"Came as"
                                rows:rows
                              footer:[_component.about stringByAppendingString:since]];
}

- (NSArray<FFSection *> *)buildSections {
  NSMutableArray<FFRow *> *rows = [NSMutableArray new];
  for (NSString *path in _component.paths) {
    [rows addObject:[FFRow rowWithTitle:path detail:FFIsHere(path) ? @"Here" : @"Missing"]];
  }
  return @[
    [self packageSection],
    [FFSection sectionWithTitle:@"What Is in It" rows:rows footer:nil],
  ];
}

@end
