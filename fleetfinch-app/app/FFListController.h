#import <UIKit/UIKit.h>

@interface FFRow : NSObject

@property(nonatomic, copy) NSString *title;
@property(nonatomic, copy) NSString *detail;
@property(nonatomic, copy) NSString *about;
@property(nonatomic, copy) void (^action)(void);
@property(nonatomic) BOOL button;
@property(nonatomic) BOOL destructive;
@property(nonatomic, copy) NSArray<NSString *> *columns;
@property(nonatomic, copy) NSIndexSet *marked;
@property(nonatomic) BOOL heading;

+ (instancetype)rowWithTitle:(NSString *)title detail:(NSString *)detail;
+ (instancetype)rowWithTitle:(NSString *)title
                      detail:(NSString *)detail
                       about:(NSString *)about;
+ (instancetype)rowWithTitle:(NSString *)title
                      detail:(NSString *)detail
                      action:(void (^)(void))action;
+ (instancetype)buttonWithTitle:(NSString *)title
                    destructive:(BOOL)destructive
                         action:(void (^)(void))action;
+ (instancetype)rowWithColumns:(NSArray<NSString *> *)columns;

@end

@interface FFSection : NSObject

@property(nonatomic, copy) NSString *title;
@property(nonatomic, copy) NSString *footer;
@property(nonatomic, copy) NSArray<FFRow *> *rows;
@property(nonatomic) NSUInteger count;
@property(nonatomic, copy) FFRow * (^rowAt)(NSUInteger index);
@property(nonatomic, copy) NSArray<NSNumber *> *widths;
@property(nonatomic, copy) NSArray<NSNumber *> *narrowWidths;

+ (instancetype)sectionWithTitle:(NSString *)title
                            rows:(NSArray<FFRow *> *)rows
                          footer:(NSString *)footer;
+ (instancetype)sectionWithTitle:(NSString *)title
                           count:(NSUInteger)count
                          footer:(NSString *)footer
                           rowAt:(FFRow * (^)(NSUInteger index))rowAt;
- (FFRow *)rowAtIndex:(NSUInteger)index;

@end

@interface FFListController : UITableViewController

- (NSArray<FFSection *> *)buildSections;
- (void)reload;

@end
