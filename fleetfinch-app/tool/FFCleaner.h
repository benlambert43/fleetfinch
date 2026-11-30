#import <Foundation/Foundation.h>

int FFCleanupCommand(NSArray<NSString *> *arguments);
int FFCydiaCommand(NSArray<NSString *> *arguments);
int FFServe(void);
void FFSay(NSString *format, ...) NS_FORMAT_FUNCTION(1, 2);
BOOL FFMakeSystemVolumeWritable(void);
void FFProgress(NSDictionary *progress);
int FFHandOver(NSString *list, NSString *verb, NSArray<NSString *> *words, int (^here)(void));
