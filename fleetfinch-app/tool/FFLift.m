#import "FFLift.h"

#import <CommonCrypto/CommonDigest.h>
#import <fcntl.h>
#import <sys/stat.h>
#import <unistd.h>

#import "FFCleanup.h"
#import "FFPatches.h"

static NSString *const FFKindKey = @"kind";
static NSString *const FFSizeKey = @"size";
static NSString *const FFModeKey = @"mode";
static NSString *const FFOwnerKey = @"owner";
static NSString *const FFGroupKey = @"group";
static NSString *const FFDigestKey = @"digest";
static NSString *const FFTargetKey = @"target";
static NSString *const FFKindFile = @"file";
static NSString *const FFKindLink = @"link";
static NSString *const FFKindFolder = @"folder";
static NSString *const FFKindOther = @"other";
static const size_t FFDigestBlock = 64 * 1024;
static const mode_t FFModeBits = 07777;

static NSString *FFDigestOfFile(NSString *path) {
  int handle = open(path.fileSystemRepresentation, O_RDONLY | O_NOFOLLOW);
  if (handle < 0) {
    return nil;
  }
  CC_SHA256_CTX context;
  CC_SHA256_Init(&context);
  unsigned char *block = malloc(FFDigestBlock);
  ssize_t got = 0;
  while ((got = read(handle, block, FFDigestBlock)) > 0 || (got < 0 && errno == EINTR)) {
    if (got > 0) {
      CC_SHA256_Update(&context, block, (CC_LONG)got);
    }
  }
  free(block);
  close(handle);
  if (got < 0) {
    return nil;
  }
  unsigned char digest[CC_SHA256_DIGEST_LENGTH];
  CC_SHA256_Final(digest, &context);
  NSMutableString *text = [NSMutableString new];
  for (size_t index = 0; index < sizeof(digest); index++) {
    [text appendFormat:@"%02x", digest[index]];
  }
  return text;
}

static NSDictionary *FFDescribe(NSString *path, BOOL deep) {
  struct stat info;
  if (lstat(path.fileSystemRepresentation, &info) != 0) {
    return nil;
  }
  NSMutableDictionary *entry = [NSMutableDictionary new];
  entry[FFModeKey] = @(info.st_mode & FFModeBits);
  entry[FFOwnerKey] = @(info.st_uid);
  entry[FFGroupKey] = @(info.st_gid);
  if (S_ISLNK(info.st_mode)) {
    char link[PATH_MAX];
    ssize_t length = readlink(path.fileSystemRepresentation, link, sizeof(link) - 1);
    link[length < 0 ? 0 : length] = '\0';
    entry[FFKindKey] = FFKindLink;
    entry[FFTargetKey] = @(link);
  } else if (S_ISDIR(info.st_mode)) {
    entry[FFKindKey] = FFKindFolder;
  } else if (S_ISREG(info.st_mode)) {
    entry[FFKindKey] = FFKindFile;
    entry[FFSizeKey] = @(info.st_size);
    if (deep) {
      NSString *digest = FFDigestOfFile(path);
      if (digest == nil) {
        return nil;
      }
      entry[FFDigestKey] = digest;
    }
  } else {
    entry[FFKindKey] = FFKindOther;
  }
  return entry;
}

static BOOL FFRecord(NSString *path, BOOL deep,
                     NSMutableDictionary<NSString *, NSDictionary *> *files) {
  NSDictionary *entry = FFDescribe(path, deep);
  if (entry == nil) {
    return NO;
  }
  files[path] = entry;
  if (!deep || ![entry[FFKindKey] isEqual:FFKindFolder]) {
    return YES;
  }
  NSFileManager *manager = [NSFileManager defaultManager];
  for (NSString *name in [manager contentsOfDirectoryAtPath:path error:NULL]) {
    @autoreleasepool {
      if (!FFRecord([path stringByAppendingPathComponent:name], deep, files)) {
        return NO;
      }
    }
  }
  return YES;
}

NSArray<NSString *> *FFMissingFromComponent(FFLiftedComponent *component) {
  NSMutableArray<NSString *> *missing = [NSMutableArray new];
  NSSet<NSString *> *patched = FFPatchedPaths(FFReadPatchJournal());
  for (NSString *path in component.paths) {
    struct stat info;
    if (![patched containsObject:path] && lstat(path.fileSystemRepresentation, &info) != 0) {
      [missing addObject:path];
    }
  }
  return missing;
}

NSArray<NSString *> *FFLiftedMissing(void) {
  NSMutableArray<NSString *> *missing = [NSMutableArray new];
  for (FFLiftedComponent *component in FFLiftedComponents()) {
    [missing addObjectsFromArray:FFMissingFromComponent(component)];
  }
  return missing;
}

NSString *FFWriteLift(NSDictionary<NSString *, NSString *> *versions) {
  NSMutableDictionary<NSString *, NSDictionary *> *files = [NSMutableDictionary new];
  NSMutableDictionary<NSString *, NSDictionary *> *components = [NSMutableDictionary new];
  for (FFLiftedComponent *component in FFLiftedComponents()) {
    NSMutableDictionary<NSString *, NSString *> *packages = [NSMutableDictionary new];
    for (NSString *package in component.packages) {
      if (versions[package] != nil) {
        packages[package] = versions[package];
      }
    }
    NSUInteger before = files.count;
    for (NSString *path in component.paths) {
      if (!FFRecord(path, ![component.changing containsObject:path], files)) {
        return [NSString stringWithFormat:@"%@ could not be read", path];
      }
    }
    components[component.identifier] = @{
      @"title" : component.title,
      @"packages" : packages,
      @"entries" : @(files.count - before),
    };
  }
  NSDictionary *lift = @{
    @"at" : [NSDate date],
    @"model" : FFDeviceModel(),
    @"system" : FFSystemVersion(),
    @"components" : components,
    @"files" : files,
  };
  if (![lift writeToFile:FFLiftPath atomically:YES] ||
      chmod(FFLiftPath.fileSystemRepresentation, 0644) != 0) {
    return @"the record of what Fleet Finch keeps could not be written";
  }
  return nil;
}

NSArray<NSString *> *FFLiftedChanged(void) {
  NSMutableArray<NSString *> *changed = [NSMutableArray new];
  NSDictionary *files = FFReadLift()[@"files"];
  if (![files isKindOfClass:[NSDictionary class]]) {
    return changed;
  }
  NSSet<NSString *> *patched = FFPatchedPaths(FFReadPatchJournal());
  for (NSString *path in [files.allKeys sortedArrayUsingSelector:@selector(compare:)]) {
    if ([patched containsObject:path]) {
      continue;
    }
    @autoreleasepool {
      NSDictionary *then = files[path];
      NSDictionary *now = FFDescribe(path, then[FFDigestKey] != nil);
      if (now == nil) {
        [changed addObject:[path stringByAppendingString:@" is gone"]];
      } else if (![now isEqualToDictionary:then]) {
        [changed addObject:[path stringByAppendingString:@" is not as it was"]];
      }
    }
  }
  return changed;
}

void FFForgetLift(void) {
  unlink(FFLiftPath.fileSystemRepresentation);
}
