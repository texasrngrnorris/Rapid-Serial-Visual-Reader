//  LibraryBook+Helpers.wift
//  ReadSVP
//  Created by Alex Boris on 2/22/26.

import Foundation
import CoreData

extension LibraryBook {
    public var chaptersArray: [BookChapter] {
        (chapters?.array as? [BookChapter] ?? []).sorted { $0.index < $1.index }
    }
}
