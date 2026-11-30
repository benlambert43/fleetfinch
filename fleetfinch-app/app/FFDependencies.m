#import "FFDependencies.h"

#import <ctype.h>

static NSString *const FFListName = @"Dependencies";
static NSString *const FFListKind = @"plist";
static NSString *const FFStatusPath = @"/private/var/lib/dpkg/status";
static NSString *const FFNamePrefix = @"Package:";
static NSString *const FFVersionPrefix = @"Version:";
static NSString *const FFStatePrefix = @"Status:";
static NSString *const FFInstalledState = @"install ok installed";

@implementation FFDependency

@end

@implementation FFDependencyList

@end

static NSString *FFText(id value) {
  return [value isKindOfClass:[NSString class]] && [value length] > 0 ? value : nil;
}

static NSArray<NSString *> *FFTexts(id listed) {
  NSMutableArray<NSString *> *texts = [NSMutableArray new];
  for (id each in [listed isKindOfClass:[NSArray class]] ? listed : @[]) {
    if (FFText(each) != nil) {
      [texts addObject:each];
    }
  }
  return texts;
}

static NSSet<NSString *> *FFReach(NSArray<NSString *> *from,
                                  NSDictionary<NSString *, FFDependency *> *named) {
  NSMutableSet<NSString *> *reached = [NSMutableSet new];
  NSMutableArray<NSString *> *waiting = [from mutableCopy];
  while (waiting.count > 0) {
    NSString *next = waiting.lastObject;
    [waiting removeLastObject];
    if (![reached containsObject:next]) {
      [reached addObject:next];
      [waiting addObjectsFromArray:named[next].needs ?: @[]];
    }
  }
  return reached;
}

FFDependencyList *FFReadDependencies(NSArray<FFLiftedComponent *> *components) {
  NSString *file = [[NSBundle mainBundle] pathForResource:FFListName ofType:FFListKind];
  NSDictionary *read = file != nil ? [NSDictionary dictionaryWithContentsOfFile:file] : nil;
  NSArray *listed = [read isKindOfClass:[NSDictionary class]] ? read[@"packages"] : nil;
  NSMutableArray<FFDependency *> *packages = [NSMutableArray new];
  NSMutableDictionary<NSString *, FFDependency *> *named = [NSMutableDictionary new];
  for (NSDictionary *each in [listed isKindOfClass:[NSArray class]] ? listed : @[]) {
    NSString *identifier = [each isKindOfClass:[NSDictionary class]] ? FFText(each[@"id"]) : nil;
    if (identifier == nil || named[identifier] != nil) {
      continue;
    }
    FFDependency *dependency = [FFDependency new];
    dependency.identifier = identifier;
    dependency.current = FFText(each[@"current"]);
    dependency.successor = FFText(each[@"successor"]);
    dependency.needs = FFTexts(each[@"needs"]);
    [packages addObject:dependency];
    named[identifier] = dependency;
  }
  NSMutableDictionary<NSString *, NSMutableArray<NSString *> *> *parts = [NSMutableDictionary new];
  for (FFLiftedComponent *component in components) {
    for (NSString *identifier in FFReach(component.packages, named)) {
      if (parts[identifier] == nil) {
        parts[identifier] = [NSMutableArray new];
      }
      [parts[identifier] addObject:component.title];
    }
  }
  for (FFDependency *dependency in packages) {
    dependency.parts = parts[dependency.identifier] ?: @[];
  }
  FFDependencyList *list = [FFDependencyList new];
  list.packages = packages;
  list.checked = FFText(read[@"checked"]);
  return list;
}

static NSString *FFValue(NSString *line, NSString *prefix) {
  return [[line substringFromIndex:prefix.length]
    stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
}

NSDictionary<NSString *, NSString *> *FFInstalledVersions(void) {
  NSMutableDictionary<NSString *, NSString *> *installed = [NSMutableDictionary new];
  NSData *data = [NSData dataWithContentsOfFile:FFStatusPath] ?: [NSData data];
  NSString *text = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding]
                     ?: [[NSString alloc] initWithData:data encoding:NSISOLatin1StringEncoding];
  for (NSString *stanza in [text componentsSeparatedByString:@"\n\n"]) {
    NSString *package = nil;
    NSString *version = nil;
    BOOL here = NO;
    for (NSString *line in [stanza componentsSeparatedByString:@"\n"]) {
      if ([line hasPrefix:FFNamePrefix]) {
        package = FFValue(line, FFNamePrefix);
      } else if ([line hasPrefix:FFVersionPrefix]) {
        version = FFValue(line, FFVersionPrefix);
      } else if ([line hasPrefix:FFStatePrefix]) {
        here = [FFValue(line, FFStatePrefix) isEqualToString:FFInstalledState];
      }
    }
    if (package.length > 0 && version.length > 0 && here) {
      installed[package] = version;
    }
  }
  return installed;
}

static int FFRank(char letter) {
  if (letter == '\0' || isdigit((unsigned char)letter)) {
    return 0;
  }
  if (isalpha((unsigned char)letter)) {
    return letter;
  }
  return letter == '~' ? -1 : (unsigned char)letter + 256;
}

static int FFComparePart(const char *one, const char *other) {
  while (*one != '\0' || *other != '\0') {
    int ahead = 0;
    while ((*one != '\0' && !isdigit((unsigned char)*one)) ||
           (*other != '\0' && !isdigit((unsigned char)*other))) {
      int difference = FFRank(*one) - FFRank(*other);
      if (difference != 0) {
        return difference;
      }
      one += *one != '\0' ? 1 : 0;
      other += *other != '\0' ? 1 : 0;
    }
    while (*one == '0') {
      one++;
    }
    while (*other == '0') {
      other++;
    }
    while (isdigit((unsigned char)*one) && isdigit((unsigned char)*other)) {
      ahead = ahead != 0 ? ahead : *one - *other;
      one++;
      other++;
    }
    if (isdigit((unsigned char)*one)) {
      return 1;
    }
    if (isdigit((unsigned char)*other)) {
      return -1;
    }
    if (ahead != 0) {
      return ahead;
    }
  }
  return 0;
}

static NSArray<NSString *> *FFVersionParts(NSString *version) {
  NSString *epoch = @"0";
  NSString *revision = @"";
  NSRange colon = [version rangeOfString:@":"];
  if (colon.location != NSNotFound) {
    epoch = [version substringToIndex:colon.location];
    version = [version substringFromIndex:NSMaxRange(colon)];
  }
  NSRange dash = [version rangeOfString:@"-" options:NSBackwardsSearch];
  if (dash.location != NSNotFound) {
    revision = [version substringFromIndex:NSMaxRange(dash)];
    version = [version substringToIndex:dash.location];
  }
  return @[ epoch, version, revision ];
}

BOOL FFVersionIsNewer(NSString *version, NSString *than) {
  if (version.length == 0 || than.length == 0) {
    return NO;
  }
  NSArray<NSString *> *one = FFVersionParts(version);
  NSArray<NSString *> *other = FFVersionParts(than);
  for (NSUInteger index = 0; index < one.count; index++) {
    int difference = FFComparePart(one[index].UTF8String, other[index].UTF8String);
    if (difference != 0) {
      return difference > 0;
    }
  }
  return NO;
}
