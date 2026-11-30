#import <Foundation/Foundation.h>

#import "FFCleaner.h"
#import "FFOnboarder.h"
#import "FFPatcher.h"
#import "FFStayJoined.h"

static NSString *const FFAppInfo = @"/Applications/FleetFinch.app/Info.plist";

static void FFUsage(void) {
  printf("Fleet Finch cleans up, patches and extends this device.\n\n"
         "  fleetfinch cleanup status        what the cleanup list holds, group by group, and\n"
         "                                   what has been removed\n"
         "  fleetfinch cleanup list [GROUP]  each thing on the list with its size\n"
         "  fleetfinch cleanup check         whether the device can still be reached\n"
         "  fleetfinch cleanup remove [GROUP | PATH ...]\n"
         "                                   remove what is listed from the system volume;\n"
         "                                   with nothing named, every group. A copy is kept\n"
         "                                   until the device has restarted and been checked,\n"
         "                                   then deleted, and the removal is for good\n"
         "  fleetfinch cydia status          what Fleet Finch keeps of what Cydia installed,\n"
         "                                   what goes with Cydia, and what has been removed\n"
         "  fleetfinch cydia list [GROUP]    each thing that goes with Cydia, with its size\n"
         "  fleetfinch cydia check           whether the untether, OpenSSH and the rest that is\n"
         "                                   kept are whole, and what a removal would refuse\n"
         "  fleetfinch cydia remove          take over what is kept, then remove Cydia, for\n"
         "                                   good once the device has restarted and been\n"
         "                                   checked\n"
         "  fleetfinch patches status        the upgrades that came with the app, in the order\n"
         "                                   they are installed, and which are installed\n"
         "  fleetfinch patches check         whether what the installed upgrades put down is\n"
         "                                   still in place\n"
         "  fleetfinch patches install [NAME ...]\n"
         "                                   install the upgrades not yet installed, one at a\n"
         "                                   time; what each replaces is kept until the device\n"
         "                                   has restarted and been checked, then deleted\n"
         "  fleetfinch onboarding status     the steps of the last onboarding, and what is left\n"
         "                                   to do\n"
         "  fleetfinch onboarding run        remove the stock apps and services and Cydia and\n"
         "                                   install the upgrades, restarting the device after\n"
         "                                   each, with Fleet Finch kept in front\n"
         "  fleetfinch onboarding done       whether onboarding is finished and permanent, which\n"
         "                                   other Fleet Finch packages require; exits with 1\n"
         "                                   if it is not\n"
         "  fleetfinch serve                 do what the app asked for (launchd does this)\n"
         "  fleetfinch keep-reachable [--for SECONDS]\n"
         "                                   ask Wi-Fi to stay joined while the device sleeps,\n"
         "                                   so that it still answers (launchd does this); with\n"
         "                                   --for, only for that many seconds of awake time\n"
         "  fleetfinch version\n");
}

int main(int argc, char **argv) {
  @autoreleasepool {
    NSMutableArray<NSString *> *arguments = [NSMutableArray new];
    for (int index = 1; index < argc; index++) {
      [arguments addObject:@(argv[index])];
    }
    NSString *verb = arguments.firstObject;
    if ([verb isEqualToString:@"cleanup"]) {
      [arguments removeObjectAtIndex:0];
      return FFCleanupCommand(arguments);
    }
    if ([verb isEqualToString:@"cydia"]) {
      [arguments removeObjectAtIndex:0];
      return FFCydiaCommand(arguments);
    }
    if ([verb isEqualToString:@"patches"]) {
      [arguments removeObjectAtIndex:0];
      return FFPatchesCommand(arguments);
    }
    if ([verb isEqualToString:@"onboarding"]) {
      [arguments removeObjectAtIndex:0];
      return FFOnboardingCommand(arguments);
    }
    if ([verb isEqualToString:@"serve"]) {
      return FFServe();
    }
    if ([verb isEqualToString:@"keep-reachable"]) {
      if (arguments.count == 1) {
        return FFKeepReachable(0);
      }
      double seconds = arguments.count == 3 ? arguments[2].doubleValue : 0;
      if (![arguments[1] isEqualToString:@"--for"] || seconds <= 0) {
        FFUsage();
        return 2;
      }
      return FFKeepReachable(seconds);
    }
    if ([verb isEqualToString:@"version"]) {
      NSDictionary *info = [NSDictionary dictionaryWithContentsOfFile:FFAppInfo];
      printf("Fleet Finch %s\n", [info[@"CFBundleShortVersionString"] description].UTF8String);
      return 0;
    }
    FFUsage();
    return verb == nil ? 0 : 2;
  }
}
