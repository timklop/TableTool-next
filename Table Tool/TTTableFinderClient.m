//
//  TTTableFinderClient.m
//  Table Tool
//

#import "TTTableFinderClient.h"

@implementation TTTableFinderClient {
    __weak NSTableView *_tableView;
    // A snapshot of the cells, row by row, and where each one starts in the combined string (one extra entry for the end)
    NSMutableArray<NSString *> *_cellStrings;
    NSMutableData *_cellStarts;
    NSInteger _columnCount;
    NSArray<NSValue *> *_selectedRanges;
}

- (instancetype)initWithTableView:(NSTableView *)tableView {
    self = [super init];
    if (self) {
        _tableView = tableView;
        _selectedRanges = @[[NSValue valueWithRange:NSMakeRange(0, 0)]];
    }
    return self;
}

- (void)invalidate {
    _cellStrings = nil;
    _cellStarts = nil;
}

#pragma mark Cells

- (NSString *)currentStringForRow:(NSInteger)row column:(NSInteger)column {
    id value = [_tableView.dataSource tableView:_tableView objectValueForTableColumn:_tableView.tableColumns[column] row:row];
    if (!value) return @"";
    return [value isKindOfClass:[NSString class]] ? value : [value description];
}

- (void)takeSnapshotIfNeeded {
    if (_cellStrings) return;
    NSInteger rowCount = _tableView.numberOfRows;
    _columnCount = _tableView.numberOfColumns;
    NSUInteger cellCount = rowCount * _columnCount;
    _cellStrings = [NSMutableArray arrayWithCapacity:cellCount];
    _cellStarts = [NSMutableData dataWithLength:(cellCount + 1) * sizeof(NSUInteger)];
    NSUInteger *starts = _cellStarts.mutableBytes;
    NSUInteger location = 0;
    for (NSInteger row = 0; row < rowCount; row++) {
        for (NSInteger column = 0; column < _columnCount; column++) {
            NSString *string = [self currentStringForRow:row column:column];
            [_cellStrings addObject:string];
            *starts++ = location;
            location += string.length;
        }
    }
    *starts = location;
}

- (NSUInteger)cellCount {
    [self takeSnapshotIfNeeded];
    return _cellStrings.count;
}

- (NSUInteger)startOfCell:(NSUInteger)cell {
    [self takeSnapshotIfNeeded];
    return ((const NSUInteger *)_cellStarts.bytes)[cell];
}

// The cell containing the character at index; an index at the very end belongs to the last cell
- (NSUInteger)cellAtIndex:(NSUInteger)index {
    NSUInteger cellCount = [self cellCount];
    const NSUInteger *starts = _cellStarts.bytes;
    // Find the last cell that starts at or before index. Empty cells share their start with the next cell.
    NSUInteger low = 0, high = cellCount;
    while (low < high) {
        NSUInteger middle = low + (high - low) / 2;
        if (starts[middle] <= index) low = middle + 1; else high = middle;
    }
    return low == 0 ? 0 : low - 1;
}

- (NSInteger)rowOfCell:(NSUInteger)cell { return (NSInteger)cell / _columnCount; }
- (NSInteger)columnOfCell:(NSUInteger)cell { return (NSInteger)cell % _columnCount; }

#pragma mark NSTextFinderClient: content

- (BOOL)isSelectable { return YES; }
- (BOOL)isEditable { return YES; }
- (BOOL)allowsMultipleSelection { return NO; }

- (NSUInteger)stringLength {
    return [self startOfCell:[self cellCount]];
}

- (NSString *)stringAtIndex:(NSUInteger)characterIndex effectiveRange:(NSRangePointer)outRange endsWithSearchBoundary:(BOOL *)outFlag {
    NSUInteger cell = [self cellAtIndex:characterIndex];
    NSUInteger start = [self startOfCell:cell];
    *outRange = NSMakeRange(start, [self startOfCell:cell + 1] - start);
    *outFlag = YES;
    return _cellStrings[cell];
}

#pragma mark NSTextFinderClient: selection

- (NSRange)firstSelectedRange {
    NSRange range = _selectedRanges.firstObject.rangeValue;
    if ([self cellCount] == 0) return NSMakeRange(0, 0);
    range.location = MIN(range.location, [self stringLength]);
    range.length = MIN(range.length, [self stringLength] - range.location);
    // After the user selected another row, continue searching from there
    NSInteger selectedRow = _tableView.selectedRow;
    if (selectedRow >= 0 && selectedRow < _tableView.numberOfRows && [self rowOfCell:[self cellAtIndex:range.location]] != selectedRow) {
        return NSMakeRange([self startOfCell:(NSUInteger)selectedRow * _columnCount], 0);
    }
    return range;
}

- (NSArray<NSValue *> *)selectedRanges {
    return @[[NSValue valueWithRange:[self firstSelectedRange]]];
}

- (void)setSelectedRanges:(NSArray<NSValue *> *)selectedRanges {
    _selectedRanges = selectedRanges.count > 0 ? [selectedRanges copy] : @[[NSValue valueWithRange:NSMakeRange(0, 0)]];
    if ([self cellCount] == 0) return;
    NSRange range = _selectedRanges.firstObject.rangeValue;
    NSInteger row = [self rowOfCell:[self cellAtIndex:range.location]];
    if (row != _tableView.selectedRow || _tableView.numberOfSelectedRows != 1) {
        [_tableView selectRowIndexes:[NSIndexSet indexSetWithIndex:(NSUInteger)row] byExtendingSelection:NO];
    }
    [self scrollRangeToVisible:range];
}

- (void)scrollRangeToVisible:(NSRange)range {
    if ([self cellCount] == 0) return;
    NSUInteger cell = [self cellAtIndex:range.location];
    [_tableView scrollRowToVisible:[self rowOfCell:cell]];
    [_tableView scrollColumnToVisible:[self columnOfCell:cell]];
}

#pragma mark NSTextFinderClient: replacing

- (BOOL)shouldReplaceCharactersInRanges:(NSArray<NSValue *> *)ranges withStrings:(NSArray<NSString *> *)strings {
    return [_tableView.dataSource respondsToSelector:@selector(tableView:setObjectValue:forTableColumn:row:)];
}

// For Replace All this is called for each match from the last to the first, so earlier matches keep their positions
- (void)replaceCharactersInRange:(NSRange)range withString:(NSString *)string {
    NSUInteger cell = [self cellAtIndex:range.location];
    NSInteger row = [self rowOfCell:cell];
    NSInteger column = [self columnOfCell:cell];
    NSRange rangeInCell = NSMakeRange(range.location - [self startOfCell:cell], range.length);

    NSString *oldString = [self currentStringForRow:row column:column];
    NSString *newString = [oldString stringByReplacingCharactersInRange:rangeInCell withString:string];
    [_tableView.dataSource tableView:_tableView setObjectValue:newString forTableColumn:_tableView.tableColumns[column] row:row];
    [_tableView setNeedsDisplayInRect:[_tableView frameOfCellAtColumn:column row:row]];

    // Keep the snapshot in step, so a following "Replace & Find" searches the new text
    NSString *storedString = [self currentStringForRow:row column:column];
    NSInteger lengthChange = (NSInteger)storedString.length - (NSInteger)_cellStrings[cell].length;
    _cellStrings[cell] = storedString;
    NSUInteger *starts = _cellStarts.mutableBytes;
    for (NSUInteger later = cell + 1; later <= _cellStrings.count; later++) {
        starts[later] += lengthChange;
    }
}

- (void)didReplaceCharacters {
    [_tableView.undoManager setActionName:@"Replace"];
}

#pragma mark NSTextFinderClient: feedback

- (NSView *)contentViewAtIndex:(NSUInteger)index effectiveCharacterRange:(NSRangePointer)outRange {
    *outRange = NSMakeRange(0, [self stringLength]);
    return _tableView;
}

- (NSArray<NSValue *> *)visibleCharacterRanges {
    if ([self cellCount] == 0) return @[];
    NSRect visibleRect = _tableView.visibleRect;
    NSRange rows = [_tableView rowsInRect:visibleRect];
    NSIndexSet *columns = [_tableView columnIndexesInRect:visibleRect];
    if (rows.length == 0 || columns.count == 0) return @[];

    NSMutableArray<NSValue *> *ranges = [NSMutableArray arrayWithCapacity:rows.length];
    for (NSUInteger row = rows.location; row < NSMaxRange(rows); row++) {
        NSUInteger start = [self startOfCell:row * _columnCount + columns.firstIndex];
        NSUInteger end = [self startOfCell:row * _columnCount + columns.lastIndex + 1];
        [ranges addObject:[NSValue valueWithRange:NSMakeRange(start, end - start)]];
    }
    return ranges;
}

// Lays out a cell as the table draws it, including the alignment its delegate sets, to find where a match is.
// Returns NO if the match can't be placed, for instance when a narrow column cuts it off.
- (BOOL)getMatchText:(NSAttributedString **)outText rect:(NSRect *)outRect cellFrame:(NSRect *)outCellFrame forRange:(NSRange)range {
    NSUInteger cellIndex = [self cellAtIndex:range.location];
    NSInteger row = [self rowOfCell:cellIndex];
    NSInteger column = [self columnOfCell:cellIndex];
    NSRect cellFrame = [_tableView frameOfCellAtColumn:column row:row];
    *outCellFrame = cellFrame;

    NSTableColumn *tableColumn = _tableView.tableColumns[column];
    NSCell *cell = [[tableColumn dataCellForRow:row] copy];
    cell.objectValue = _cellStrings[cellIndex];
    if ([_tableView.delegate respondsToSelector:@selector(tableView:willDisplayCell:forTableColumn:row:)]) {
        [_tableView.delegate tableView:_tableView willDisplayCell:cell forTableColumn:tableColumn row:row];
    }
    NSAttributedString *text = cell.attributedStringValue;
    NSRange rangeInCell = NSIntersectionRange(NSMakeRange(range.location - [self startOfCell:cellIndex], range.length), NSMakeRange(0, text.length));
    if (rangeInCell.length == 0) return NO;

    static const CGFloat textPadding = 2; // NSTextFieldCell's line fragment padding
    NSRect textRect = NSInsetRect([cell titleRectForBounds:cellFrame], textPadding, 0);
    CGFloat textWidth = text.size.width;
    CGFloat textStart = NSMinX(textRect);
    if (cell.alignment == NSTextAlignmentRight) textStart = NSMaxX(textRect) - textWidth;
    else if (cell.alignment == NSTextAlignmentCenter) textStart = NSMidX(textRect) - textWidth / 2;

    CGFloat matchStart = textStart + [text attributedSubstringFromRange:NSMakeRange(0, rangeInCell.location)].size.width;
    NSAttributedString *matchText = [text attributedSubstringFromRange:rangeInCell];
    NSRect matchRect = NSMakeRect(matchStart, NSMinY(textRect), matchText.size.width, NSHeight(textRect));
    if (!NSContainsRect(cellFrame, matchRect)) return NO;

    *outText = matchText;
    *outRect = matchRect;
    return YES;
}

- (NSArray<NSValue *> *)rectsForCharacterRange:(NSRange)range {
    NSAttributedString *text;
    NSRect matchRect, cellFrame;
    BOOL placed = [self getMatchText:&text rect:&matchRect cellFrame:&cellFrame forRange:range];
    // A match that can't be placed is indicated by its whole cell
    return @[[NSValue valueWithRect:placed ? NSMakeRect(NSMinX(matchRect), NSMinY(cellFrame), NSWidth(matchRect), NSHeight(cellFrame)) : cellFrame]];
}

// The table's cells don't draw into the find indicator, so draw the matched text there
- (void)drawCharactersInRange:(NSRange)range forContentView:(NSView *)view {
    NSAttributedString *text;
    NSRect matchRect, cellFrame;
    if (![self getMatchText:&text rect:&matchRect cellFrame:&cellFrame forRange:range]) return;
    NSMutableAttributedString *matchText = [text mutableCopy];
    // The find indicator is yellow in light and dark mode
    if (view.isDrawingFindIndicator) {
        [matchText addAttribute:NSForegroundColorAttributeName value:[NSColor blackColor] range:NSMakeRange(0, matchText.length)];
    }
    [matchText drawWithRect:matchRect options:NSStringDrawingUsesLineFragmentOrigin];
}

@end
