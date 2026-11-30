//
//  TTTableView.h
//  Table Tool
//

#import <Cocoa/Cocoa.h>

// Shows where the table ends: outside its rows and columns there is no grid,
// and the background differs from the cells, so missing rows don't look like empty ones.
//
// Command-Return finishes editing a cell without moving to another one.
//
// Edit › Find shows a find bar above the table that searches and replaces cell values.
@interface TTTableView : NSTableView

// Call when cell values, rows or the order of the columns changed, so finding stays in step
- (void)noteContentsChanged;

@end
