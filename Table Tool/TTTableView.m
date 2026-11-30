//
//  TTTableView.m
//  Table Tool
//

#import "TTTableView.h"
#import "TTTableFinderClient.h"

@implementation TTTableView {
    NSTextFinder *_textFinder;
    TTTableFinderClient *_finderClient;
}

+ (NSColor *)backgroundBehindCellsColor {
    // Light grey as in Table Tool 1.x. In dark mode, as elsewhere in macOS, the content is the darker part.
    return [NSColor colorWithName:@"TTTableBackgroundColor" dynamicProvider:^NSColor *(NSAppearance *appearance) {
        BOOL dark = [[appearance bestMatchFromAppearancesWithNames:@[NSAppearanceNameAqua, NSAppearanceNameDarkAqua]] isEqualToString:NSAppearanceNameDarkAqua];
        return [NSColor colorWithCalibratedWhite:dark ? 0.17 : 0.96 alpha:1];
    }];
}

- (void)awakeFromNib {
    [super awakeFromNib];
    self.backgroundColor = [TTTableView backgroundBehindCellsColor];
}

- (BOOL)performKeyEquivalent:(NSEvent *)event {
    // Command-Return finishes editing in place. Without this the field editor ignores it.
    NSEventModifierFlags modifiers = event.modifierFlags & NSEventModifierFlagDeviceIndependentFlagsMask;
    BOOL isReturnOrEnter = [event.charactersIgnoringModifiers isEqualToString:@"\r"] || [event.charactersIgnoringModifiers isEqualToString:@"\x03"];
    if (self.currentEditor && modifiers == NSEventModifierFlagCommand && isReturnOrEnter) {
        [self.window makeFirstResponder:self];
        return YES;
    }
    return [super performKeyEquivalent:event];
}

#pragma mark Find and replace

- (NSTextFinder *)textFinder {
    if (!_textFinder) {
        _finderClient = [[TTTableFinderClient alloc] initWithTableView:self];
        _textFinder = [[NSTextFinder alloc] init];
        _textFinder.client = _finderClient;
        _textFinder.findBarContainer = self.enclosingScrollView;
        _textFinder.incrementalSearchingEnabled = YES;
    }
    return _textFinder;
}

- (void)performTextFinderAction:(id)sender {
    [self.textFinder performAction:[sender tag]];
}

- (BOOL)validateUserInterfaceItem:(id<NSValidatedUserInterfaceItem>)item {
    if (item.action == @selector(performTextFinderAction:)) {
        return [self.textFinder validateAction:item.tag];
    }
    return [super validateUserInterfaceItem:item];
}

- (void)noteContentsChanged {
    [_finderClient invalidate];
    [_textFinder noteClientStringWillChange];
}

- (void)drawGridInClipRect:(NSRect)clipRect {
    NSInteger rowCount = self.numberOfRows;
    NSInteger columnCount = self.numberOfColumns;
    if (rowCount == 0 || columnCount == 0) return;

    NSRect tableRect = NSUnionRect([self rectOfRow:0], [self rectOfRow:rowCount - 1]);
    tableRect.size.width = NSMaxX([self rectOfColumn:columnCount - 1]) - NSMinX(tableRect);

    [NSGraphicsContext saveGraphicsState];
    NSRectClip(tableRect);
    [super drawGridInClipRect:NSIntersectionRect(clipRect, tableRect)];
    [NSGraphicsContext restoreGraphicsState];
}

@end
