#import "FFPatches.h"

NSString *const FFPatchFolder = @"/Applications/FleetFinch.app/Patches";
NSString *const FFPatchIndexPath = @"/Applications/FleetFinch.app/Patches/Patches.plist";
NSString *const FFPatchJournalPath = @"/private/var/FleetFinch/patches.plist";
NSString *const FFPatchedFolder = @"/private/var/FleetFinch/Patched";
NSString *const FFListPatches = @"patches";
NSString *const FFVerbInstall = @"install";
NSString *const FFVerbUndo = @"undo";
NSString *const FFCheckTrustStore = @"trust-store";
NSString *const FFCheckRuns = @"runs";
NSString *const FFCheckLoads = @"loads";
NSString *const FFCheckScript = @"script";
NSString *const FFEntryFile = @"file";
NSString *const FFEntryLink = @"link";
NSString *const FFEntryRemove = @"remove";

static NSString *const FFPayloadFolder = @"files";
static NSString *const FFPatchManifest = @"patch.plist";
static const int FFOctal = 8;
static const unsigned FFPlainMode = 0644;
static const unsigned FFModeBits = 07777;

@implementation FFPatchFile

@end

@implementation FFPatchLink

@end

@implementation FFPatch

- (NSString *)name {
  return [NSString stringWithFormat:@"%@ %@", self.title, self.version];
}

- (NSArray<NSString *> *)paths {
  NSMutableArray<NSString *> *paths = [NSMutableArray new];
  for (FFPatchFile *file in self.files) {
    [paths addObject:file.path];
  }
  for (FFPatchLink *link in self.links) {
    [paths addObject:link.path];
  }
  [paths addObjectsFromArray:self.removes];
  return paths;
}

@end

static NSString *FFText(id value) {
  return [value isKindOfClass:[NSString class]] && [value length] > 0 ? value : nil;
}

static NSArray *FFList(id value) {
  return [value isKindOfClass:[NSArray class]] ? value : @[];
}

static NSArray<NSString *> *FFTexts(id value) {
  NSMutableArray<NSString *> *texts = [NSMutableArray new];
  for (id each in FFList(value)) {
    if (FFText(each) != nil) {
      [texts addObject:each];
    }
  }
  return texts;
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

static BOOL FFIsNumber(id value) {
  return [value isKindOfClass:[NSNumber class]] && [value longLongValue] >= 0;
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
  file.owner = FFIsNumber(entry[@"owner"]) ? (uid_t)[entry[@"owner"] unsignedIntValue] : 0;
  file.group = FFIsNumber(entry[@"group"]) ? (gid_t)[entry[@"group"] unsignedIntValue] : 0;
  NSMutableArray<NSString *> *expects = [NSMutableArray new];
  for (NSString *each in FFTexts(entry[@"expects"])) {
    [expects addObject:each.lowercaseString];
  }
  file.expects = expects;
  return file;
}

static FFPatchLink *FFReadPatchLink(NSDictionary *entry) {
  if (![entry isKindOfClass:[NSDictionary class]]) {
    return nil;
  }
  NSString *path = FFText(entry[@"path"]);
  NSString *target = FFText(entry[@"target"]);
  if (path == nil || target == nil || !FFIsPlainPath(path) ||
      [target rangeOfString:@"\0"].location != NSNotFound) {
    return nil;
  }
  FFPatchLink *link = [FFPatchLink new];
  link.path = path;
  link.target = target;
  return link;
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
  NSMutableArray<FFPatchLink *> *links = [NSMutableArray new];
  for (NSDictionary *entry in FFList(manifest[@"links"])) {
    FFPatchLink *link = FFReadPatchLink(entry);
    if (link == nil) {
      return nil;
    }
    [links addObject:link];
  }
  patch.links = links;
  NSArray<NSString *> *removes = FFTexts(manifest[@"removes"]);
  for (NSString *path in removes) {
    if (!FFIsPlainPath(path)) {
      return nil;
    }
  }
  patch.removes = removes;
  patch.needs = FFTexts(manifest[@"needs"]);
  patch.upgrades = FFTexts(manifest[@"upgrades"]);
  NSMutableArray<NSString *> *restarts = [NSMutableArray new];
  for (NSString *program in FFTexts(manifest[@"restarts"])) {
    if (FFIsPlainPath(program)) {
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
  NSArray<NSString *> *paths = [patch paths];
  if (patch.identifier == nil || patch.title == nil || patch.version == nil ||
      files.count + links.count == 0 || [NSSet setWithArray:paths].count != paths.count ||
      [patch.needs containsObject:patch.identifier]) {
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

NSDictionary<NSString *, NSString *> *FFPatchedVersions(NSArray<FFPatch *> *patches,
                                                        NSDictionary *journal) {
  NSMutableDictionary<NSString *, NSString *> *versions = [NSMutableDictionary new];
  for (FFPatch *patch in patches) {
    if (FFPatchIsInstalled(journal, patch)) {
      for (NSString *row in patch.upgrades) {
        versions[row] = patch.version;
      }
    }
  }
  return versions;
}

NSSet<NSString *> *FFPatchedPaths(NSDictionary *journal) {
  NSMutableSet<NSString *> *paths = [NSMutableSet new];
  for (NSDictionary *record in FFList(journal[@"patches"])) {
    if (![record isKindOfClass:[NSDictionary class]] || record[@"undone"] != nil ||
        record[@"at"] == nil) {
      continue;
    }
    for (NSDictionary *entry in FFList(record[@"files"])) {
      if ([entry isKindOfClass:[NSDictionary class]] && FFText(entry[@"path"]) != nil) {
        [paths addObject:entry[@"path"]];
      }
    }
  }
  return paths;
}
