#import <Foundation/Foundation.h>

int FFCleanupCommand(NSArray<NSString *> *arguments);
int FFCydiaCommand(NSArray<NSString *> *arguments);
int FFServe(void);
int FFRemove(NSArray<NSString *> *words);
int FFRemoveCydia(void);
int FFRunTool(NSArray<NSString *> *arguments);
void FFSay(NSString *format, ...) NS_FORMAT_FUNCTION(1, 2);
BOOL FFMakeSystemVolumeWritable(void);
void FFProgress(NSDictionary *progress);
int FFHandOver(NSString *list, NSString *verb, NSArray<NSString *> *words, int (^here)(void));
