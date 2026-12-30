import Foundation

struct LastRun: Equatable {
    enum End { case crash, freeze }

    let end: End
    let suspect: String?
    let failedCleanUp: String?
    let date: Date
    let events: String
    var stack: String?
}
