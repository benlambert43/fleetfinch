#import "FFCleanupGroupController.h"

#import "FFCleanup.h"
#import "FFStore.h"

static NSString *const FFServiceExtension = @"plist";
static NSString *const FFVendorPrefix = @"com.apple.";

static NSString *FFShownName(NSString *path) {
  NSString *name = path.lastPathComponent;
  if ([name.pathExtension isEqualToString:FFServiceExtension]) {
    name = name.stringByDeletingPathExtension;
  }
  return [name hasPrefix:FFVendorPrefix] ? [name substringFromIndex:FFVendorPrefix.length] : name;
}

@implementation FFCleanupGroupController {
  FFCleanupGroup *_group;
}

- (instancetype)initWithGroup:(FFCleanupGroup *)group {
  self = [super init];
  if (self) {
    _group = group;
    self.title = group.title;
  }
  return self;
}

- (void)viewDidAppear:(BOOL)animated {
  [super viewDidAppear:animated];
  [[FFStore shared] measureList:_group.list first:_group.identifier];
}

- (void)ask:(NSString *)verb title:(NSString *)title message:(NSString *)message {
  UIAlertController *alert =
    [UIAlertController alertControllerWithTitle:title
                                        message:message
                                 preferredStyle:UIAlertControllerStyleAlert];
  NSString *identifier = _group.identifier;
  [alert addAction:[UIAlertAction actionWithTitle:@"Cancel"
                                            style:UIAlertActionStyleCancel
                                          handler:nil]];
  [alert addAction:[UIAlertAction actionWithTitle:title
                                            style:UIAlertActionStyleDestructive
                                          handler:^(UIAlertAction *action) {
                                            FFSendRequest(FFListStock, verb, @[ identifier ]);
                                          }]];
  [self presentViewController:alert animated:YES completion:nil];
}

- (NSArray<FFSection *> *)buildSections {
  FFStore *store = [FFStore shared];
  FFListStatus *status = [store statusOfList:_group.list];
  FFCleanupCount *count = [status countOfGroup:_group.identifier];
  BOOL whole = [_group.list isEqualToString:FFListCydia];
  NSUInteger present = count.present;
  NSUInteger removed = count.removed;
  NSArray<NSString *> *paths = _group.paths;
  FFRow * (^rowAt)(NSUInteger) = ^(NSUInteger index) {
    NSString *path = paths[index];
    FFItemState state = [status stateOfPath:path];
    NSString *said = state == FFItemPresent ? @"Installed"
                                            : (state == FFItemRemoved ? @"Removed" : @"Not here");
    NSNumber *size = [status sizeOfPath:path];
    if (size != nil && state != FFItemAbsent) {
      said = [NSString stringWithFormat:@"%@, %@", said, FFFormatBytes(size.unsignedLongLongValue)];
    }
    return [FFRow rowWithTitle:whole ? path : FFShownName(path)
                        detail:status != nil ? said : @"Checking"];
  };
  NSMutableArray<FFRow *> *actions = [NSMutableArray new];
  __weak FFCleanupGroupController *weak = self;
  NSDictionary *progress = store.progress;
  if (status == nil) {
    [actions addObject:[FFRow rowWithTitle:@"Working" detail:@"Checking"]];
  } else if (whole) {
    NSString *state = present > 0 ? (removed > 0 ? @"Partly removed" : @"Installed")
                                  : (removed > 0 ? @"Removed, a copy is kept" : @"Not here");
    [actions addObject:[FFRow rowWithTitle:@"With Cydia" detail:state]];
  } else if ([progress[@"running"] boolValue]) {
    NSString *step = [NSString stringWithFormat:@"%@ of %@", progress[@"done"], progress[@"total"]];
    [actions addObject:[FFRow rowWithTitle:@"Working" detail:step]];
  } else {
    if (present > 0) {
      [actions addObject:[FFRow buttonWithTitle:@"Remove This Group"
                                    destructive:YES
                                         action:^{
                                           [weak ask:FFVerbRemove
                                               title:@"Remove"
                                             message:@"It is copied to the data volume first, so "
                                                     @"it can be put back."];
                                         }]];
    }
    if (removed > 0) {
      [actions addObject:[FFRow buttonWithTitle:@"Put This Group Back"
                                    destructive:NO
                                         action:^{
                                           [weak ask:FFVerbRestore
                                               title:@"Put Back"
                                             message:@"It is copied back to where it was."];
                                         }]];
    }
  }
  NSMutableArray<FFSection *> *sections = [NSMutableArray new];
  if (actions.count > 0) {
    [sections addObject:[FFSection sectionWithTitle:nil rows:actions footer:_group.about]];
  }
  [sections addObject:[FFSection sectionWithTitle:@"What Is in It"
                                            count:paths.count
                                           footer:nil
                                            rowAt:rowAt]];
  return sections;
}

@end
