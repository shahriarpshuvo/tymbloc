extension Plan {
    public static let starterRoutine: [Block] = {
        func routine(_ id: String, _ title: String, _ start: Int, _ detail: String, _ message: String) -> Block {
            Block(id: id, kind: .routine, title: title, start: start, detail: detail, message: message)
        }
        func deep(_ number: Int, _ start: Int, _ tasks: [String]) -> Block {
            Block(id: "deep-\(number)", kind: .deepWork, title: "Deep Work \(number)", start: start, message: "Start Deep Work \(number)", tasks: tasks)
        }
        return [
            routine("fajr", "Fajr", 330, "Morning rituals", "It's time for the Fajr prayer"),
            routine("sleep", "Sleep", 390, "", "It's time to go to sleep"),
            routine("dhuhr", "Dhuhr", 750, "Bath, lunch", "It's time for the Dhuhr prayer"),
            deep(1, 870, ["Marketing and outreach"]),
            routine("asr", "Asr", 930, "Tea break", "It's time for the Asr prayer"),
            deep(2, 960, ["Marketing and outreach"]),
            routine("maghrib", "Maghrib", 1020, "Snack, walk, family", "It's time for the Maghrib prayer"),
            deep(3, 1140, ["Client work"]),
            deep(4, 1215, ["Client work"]),
            routine("esha", "Esha", 1290, "Dinner, meetings, family", "It's time for the Esha prayer"),
            deep(5, 1380, ["Product development"]),
            deep(6, 1455, ["Product development"]),
            deep(7, 1530, ["Product development"]),
            deep(8, 1605, ["Product development"]),
            deep(9, 1635, ["Learning or reading"]),
            deep(10, 1710, ["Closing rituals", "Reading a book"]),
        ]
    }()
}
