#import "FFPatches.h"

NSString *const FFPatchFolder = @"/Applications/FleetFinch.app/Patches";
NSString *const FFPatchIndexPath = @"/Applications/FleetFinch.app/Patches/Patches.plist";
NSString *const FFPatchJournalPath = @"/private/var/FleetFinch/patches.plist";
NSString *const FFPatchedFolder = @"/private/var/FleetFinch/Patched";
NSString *const FFListPatches = @"patches";
NSString *const FFVerbInstall = @"install";
NSString *const FFVerbUndo = @"undo";
NSString *const FFCheckTrustStore = @"trust-store";

static NSString *const FFPayloadFolder = @"files";
static NSString *const FFPatchManifest = @"patch.plist";
static const int FFOctal = 8;
static const unsigned FFPlainMode = 0644;
static const unsigned FFModeBits = 07777;

@implementation FFPatchFile

@end

@implementation FFPatch

- (NSString *)name {
  return [NSString stringWithFormat:@"%@ %@", self.title, self.version];
}

@end

static NSString *FFText(id value) {
  return [value isKindOfClass:[NSString class]] && [value length] > 0 ? value : nil;
}

static NSArray *FFList(id value) {
  return [value isKindOfClass:[NSArray class]] ? value : @[];
}

static BOOL FFIsPlainPath(NSString *path) {
  if (![path hasPrefix:@"/"] || [path hasSuffix:@"/"]) {
    return NO;
  }
  for (NSString *part in [[path substringFromIndex:1] componentsSeparatedByString:@"/"]) {
    if (part.length == 0 || [part isEqualToString:@"."] || [part isEqualToString:@".."]) {
      return NO;
    }
  }
  return YES;
}

static FFPatchFile *FFReadPatchFile(NSDictionary *entry, NSString *folder) {
  if (![entry isKindOfClass:[NSDictionary class]]) {
    return nil;
  }
  NSString *path = FFText(entry[@"path"]);
  NSString *digest = FFText(entry[@"sha256"]);
  if (path == nil || digest == nil || !FFIsPlainPath(path)) {
    return nil;
  }
  FFPatchFile *file = [FFPatchFile new];
  file.path = path;
  file.digest = digest.lowercaseString;
  file.source =
    [[folder stringByAppendingPathComponent:FFPayloadFolder] stringByAppendingString:path];
  NSString *mode = FFText(entry[@"mode"]);
  file.mode = mode != nil ? (unsigned)strtoul(mode.UTF8String, NULL, FFOctal) & FFModeBits
                          : FFPlainMode;
  file.size = [entry[@"size"] respondsToSelector:@selector(unsignedLongLongValue)]
                ? [entry[@"size"] unsignedLongLongValue]
                : 0;
  return file;
}

static FFPatch *FFReadPatch(NSString *folder) {
  NSDictionary *manifest = [NSDictionary
    dictionaryWithContentsOfFile:[folder stringByAppendingPathComponent:FFPatchManifest]];
  if (![manifest isKindOfClass:[NSDictionary class]]) {
    return nil;
  }
  FFPatch *patch = [FFPatch new];
  patch.identifier = FFText(manifest[@"id"]);
  patch.title = FFText(manifest[@"title"]);
  patch.version = FFText(manifest[@"version"]);
  patch.about = FFText(manifest[@"about"]) ?: @"";
  patch.folder = folder;
  NSMutableArray<FFPatchFile *> *files = [NSMutableArray new];
  for (NSDictionary *entry in FFList(manifest[@"files"])) {
    FFPatchFile *file = FFReadPatchFile(entry, folder);
    if (file == nil) {
      return nil;
    }
    [files addObject:file];
  }
  patch.files = files;
  NSMutableArray<NSString *> *restarts = [NSMutableArray new];
  for (id program in FFList(manifest[@"restarts"])) {
    if (FFText(program) != nil && FFIsPlainPath(program)) {
      [restarts addObject:program];
    }
  }
  patch.restarts = restarts;
  NSMutableArray<NSDictionary *> *checks = [NSMutableArray new];
  for (id check in FFList(manifest[@"checks"])) {
    if ([check isKindOfClass:[NSDictionary class]]) {
      [checks addObject:check];
    }
  }
  patch.checks = checks;
  if (patch.identifier == nil || patch.title == nil || patch.version == nil || files.count == 0) {
    return nil;
  }
  return patch;
}

NSArray<FFPatch *> *FFBundledPatches(void) {
  NSDictionary *index = [NSDictionary dictionaryWithContentsOfFile:FFPatchIndexPath];
  NSMutableArray<FFPatch *> *patches = [NSMutableArray new];
  NSMutableSet<NSString *> *seen = [NSMutableSet new];
  for (id name in FFList([index isKindOfClass:[NSDictionary class]] ? index[@"patches"] : nil)) {
    if (FFText(name) == nil || [name rangeOfString:@"/"].location != NSNotFound) {
      continue;
    }
    FFPatch *patch = FFReadPatch([FFPatchFolder stringByAppendingPathComponent:name]);
    if (patch != nil && ![seen containsObject:patch.identifier]) {
      [seen addObject:patch.identifier];
      [patches addObject:patch];
    }
  }
  return patches;
}

NSDictionary *FFReadPatchJournal(void) {
  NSDictionary *journal = [NSDictionary dictionaryWithContentsOfFile:FFPatchJournalPath];
  return [journal isKindOfClass:[NSDictionary class]] ? journal : @{};
}

NSDictionary *FFPatchRecord(NSDictionary *journal, NSString *identifier) {
  NSDictionary *found = nil;
  for (NSDictionary *record in FFList(journal[@"patches"])) {
    if ([record isKindOfClass:[NSDictionary class]] && [record[@"id"] isEqual:identifier] &&
        record[@"undone"] == nil) {
      found = record;
    }
  }
  return found;
}

BOOL FFPatchIsInstalled(NSDictionary *journal, FFPatch *patch) {
  NSDictionary *record = FFPatchRecord(journal, patch.identifier);
  return record[@"at"] != nil && [record[@"version"] isEqual:patch.version];
}

BOOL FFPatchAwaitsRestart(NSDictionary *journal, FFPatch *patch) {
  NSDictionary *record = FFPatchRecord(journal, patch.identifier);
  return FFPatchIsInstalled(journal, patch) && record[@"survived"] == nil;
}
