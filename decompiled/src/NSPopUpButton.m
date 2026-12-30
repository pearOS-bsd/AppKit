/* NSPopUpButton.m — 1:1 (core). Delegates to NSPopUpButtonCell.
 * Evidence ../evidence/popup (indexOfSelectedItem 0x1850e667c -> cell). */
#import "NSPopUpButton.h"

@implementation NSPopUpButton

+ (Class)cellClass { return [NSPopUpButtonCell class]; }
- (NSPopUpButtonCell *)pcell { return (NSPopUpButtonCell *)self.cell; }

- (BOOL)pullsDown { return [self.pcell pullsDown]; }
- (void)setPullsDown:(BOOL)v { [self.pcell setPullsDown:v]; }
- (NSInteger)numberOfItems { return [self.pcell numberOfItems]; }
- (NSInteger)indexOfSelectedItem { return [self.pcell indexOfSelectedItem]; }
- (NSMenuItem *)selectedItem { return [self.pcell selectedItem]; }
- (void)addItemWithTitle:(NSString *)title { [self.pcell addItemWithTitle:title]; }
- (void)selectItemAtIndex:(NSInteger)index { [self.pcell selectItemAtIndex:index]; }
- (NSString *)titleOfSelectedItem { return [self.pcell titleOfSelectedItem]; }
- (NSMenu *)menu { return [self.pcell menu]; }
- (void)setMenu:(NSMenu *)m { [self.pcell setMenu:m]; [self setNeedsDisplay:YES]; }
- (NSArray *)itemArray { return [self.pcell itemArray]; }
- (NSArray *)itemTitles { return [self.pcell itemTitles]; }
- (NSInteger)selectedTag { return [self.pcell selectedTag]; }
- (void)addItemsWithTitles:(NSArray *)t { [self.pcell addItemsWithTitles:t]; [self setNeedsDisplay:YES]; }
- (BOOL)selectItemWithTag:(NSInteger)t { BOOL r = [self.pcell selectItemWithTag:t]; [self setNeedsDisplay:YES]; return r; }
- (void)selectItem:(NSMenuItem *)it { [self.pcell selectItem:it]; [self setNeedsDisplay:YES]; }
- (void)selectItemWithTitle:(NSString *)t { [self.pcell selectItemWithTitle:t]; [self setNeedsDisplay:YES]; }
- (void)removeAllItems { [self.pcell removeAllItems]; [self setNeedsDisplay:YES]; }

@end
