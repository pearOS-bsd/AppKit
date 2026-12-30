/* NSPopUpButton.h — 1:1 (core). NSButton backed by NSPopUpButtonCell; delegates. */
#import "NSButton.h"
#import "NSPopUpButtonCell.h"

NS_ASSUME_NONNULL_BEGIN

@interface NSPopUpButton : NSButton
@property BOOL pullsDown;
@property (readonly) NSInteger numberOfItems;
@property (readonly) NSInteger indexOfSelectedItem;
@property (nullable, readonly) NSMenuItem *selectedItem;
- (void)addItemWithTitle:(NSString *)title;
- (void)selectItemAtIndex:(NSInteger)index;
- (nullable NSString *)titleOfSelectedItem;
@property (readonly) NSInteger selectedTag;
@property (readonly, copy) NSArray<NSMenuItem *> *itemArray;
@property (readonly, copy) NSArray<NSString *> *itemTitles;
- (void)addItemsWithTitles:(NSArray<NSString *> *)titles;
- (BOOL)selectItemWithTag:(NSInteger)tag;
- (void)selectItemWithTitle:(NSString *)title;
- (void)selectItem:(nullable NSMenuItem *)item;
- (void)removeAllItems;
@property (nullable, strong) NSMenu *menu;
@end

NS_ASSUME_NONNULL_END
