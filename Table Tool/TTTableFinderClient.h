//
//  TTTableFinderClient.h
//  Table Tool
//

#import <Cocoa/Cocoa.h>

// Lets NSTextFinder (the find bar) search and replace the cells of a table view.
// The cells are presented as one string, row by row in the order the columns are shown,
// and a match never spans two cells. Values are read from and written to the table's data source,
// so a replacement is an ordinary, undoable edit of a cell.
@interface TTTableFinderClient : NSObject <NSTextFinderClient>

- (instancetype)initWithTableView:(NSTableView *)tableView;

// Call when cell values, rows or the order of the columns changed
- (void)invalidate;

@end
