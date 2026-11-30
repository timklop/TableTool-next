//
//  TTTableFinderClientTests.m
//  Table ToolTests
//

#import <Cocoa/Cocoa.h>
#import <XCTest/XCTest.h>
#import "TTTableFinderClient.h"

// A table's data source holding strings, with column identifiers as indexes into each row
@interface TTFinderTestDataSource : NSObject <NSTableViewDataSource>
@property NSMutableArray<NSMutableArray<NSString *> *> *rows;
@end

@implementation TTFinderTestDataSource
- (NSInteger)numberOfRowsInTableView:(NSTableView *)tableView {
    return self.rows.count;
}
- (id)tableView:(NSTableView *)tableView objectValueForTableColumn:(NSTableColumn *)tableColumn row:(NSInteger)row {
    return self.rows[row][tableColumn.identifier.integerValue];
}
- (void)tableView:(NSTableView *)tableView setObjectValue:(id)object forTableColumn:(NSTableColumn *)tableColumn row:(NSInteger)row {
    self.rows[row][tableColumn.identifier.integerValue] = object;
}
@end

@interface TTTableFinderClientTests : XCTestCase {
    NSTableView *tableView;
    TTFinderTestDataSource *dataSource;
    TTTableFinderClient *client;
}
@end

@implementation TTTableFinderClientTests

- (void)setUp {
    [super setUp];
    dataSource = [[TTFinderTestDataSource alloc] init];
    dataSource.rows = [@[[@[@"apple", @"", @"pear"] mutableCopy],
                         [@[@"", @"apple pie", @"plum"] mutableCopy]] mutableCopy];
    tableView = [[NSTableView alloc] initWithFrame:NSMakeRect(0, 0, 400, 200)];
    for (NSInteger column = 0; column < 3; column++) {
        [tableView addTableColumn:[[NSTableColumn alloc] initWithIdentifier:[NSString stringWithFormat:@"%ld", (long)column]]];
    }
    tableView.dataSource = dataSource;
    [tableView reloadData];
    client = [[TTTableFinderClient alloc] initWithTableView:tableView];
}

// The text of all cells, as NSTextFinder sees it, with "|" between cells
- (NSString *)cellsAsSeenByFinder {
    NSMutableArray *cells = [NSMutableArray array];
    NSUInteger index = 0;
    while (index < client.stringLength) {
        NSRange range;
        BOOL boundary = NO;
        NSString *string = [client stringAtIndex:index effectiveRange:&range endsWithSearchBoundary:&boundary];
        XCTAssertEqual(range.location, index);
        XCTAssertEqual(range.length, string.length);
        XCTAssertTrue(boundary, "A match must not span two cells");
        [cells addObject:string];
        index = NSMaxRange(range);
    }
    return [cells componentsJoinedByString:@"|"];
}

- (void)testCellsAreSearchedRowByRowAndEmptyCellsAreSkipped {
    XCTAssertEqual(client.stringLength, (NSUInteger)(5 + 4 + 9 + 4));
    XCTAssertEqualObjects([self cellsAsSeenByFinder], @"apple|pear|apple pie|plum");
}

- (void)testCellsFollowTheOrderTheColumnsAreShownIn {
    [tableView moveColumn:2 toColumn:0];
    [client invalidate];
    XCTAssertEqualObjects([self cellsAsSeenByFinder], @"pear|apple|plum|apple pie");
}

- (void)testReplaceAllFromLastToFirstMatch {
    // "apple" at 0 in the first cell and at 9 in the third non-empty cell; NSTextFinder replaces the last one first
    [client replaceCharactersInRange:NSMakeRange(9, 5) withString:@"cherry"];
    [client replaceCharactersInRange:NSMakeRange(0, 5) withString:@"fig"];
    XCTAssertEqualObjects(dataSource.rows[0][0], @"fig");
    XCTAssertEqualObjects(dataSource.rows[1][1], @"cherry pie");
    XCTAssertEqualObjects(dataSource.rows[0][2], @"pear");
}

- (void)testTwoMatchesInOneCell {
    dataSource.rows[1][1] = @"pie and pie";
    [client invalidate];
    NSUInteger cellStart = 5 + 4;
    [client replaceCharactersInRange:NSMakeRange(cellStart + 8, 3) withString:@"cake"];
    [client replaceCharactersInRange:NSMakeRange(cellStart, 3) withString:@"tart"];
    XCTAssertEqualObjects(dataSource.rows[1][1], @"tart and cake");
}

- (void)testReplacingUpdatesTheTextForTheNextSearch {
    [client replaceCharactersInRange:NSMakeRange(0, 5) withString:@"fig"];
    XCTAssertEqual(client.stringLength, (NSUInteger)(3 + 4 + 9 + 4));
    XCTAssertEqualObjects([self cellsAsSeenByFinder], @"fig|pear|apple pie|plum");
}

- (void)testSelectingAMatchSelectsItsRow {
    client.selectedRanges = @[[NSValue valueWithRange:NSMakeRange(9 + 6, 3)]]; // "pie"
    XCTAssertEqual(tableView.selectedRow, 1);
    XCTAssertEqual(client.firstSelectedRange.location, (NSUInteger)(9 + 6));
}

- (void)testSearchContinuesFromARowTheUserSelected {
    client.selectedRanges = @[[NSValue valueWithRange:NSMakeRange(0, 5)]];
    [tableView selectRowIndexes:[NSIndexSet indexSetWithIndex:1] byExtendingSelection:NO];
    XCTAssertEqual(client.firstSelectedRange.location, (NSUInteger)(5 + 4), "Should start at the first cell of the selected row");
}

@end
