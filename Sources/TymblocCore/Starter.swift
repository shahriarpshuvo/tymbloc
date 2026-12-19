extension Plan {
    public static let starterProjects = [
        Project(id: "marketing", name: "Marketing", color: 0),
        Project(id: "clients", name: "Client work", color: 1),
        Project(id: "product", name: "Product", color: 2),
        Project(id: "learning", name: "Learning", color: 3),
    ]

    public static let starterRoutine: [Block] = {
        func routine(_ id: String, _ title: String, _ start: Int, _ detail: String, _ message: String) -> Block {
            Block(id: id, kind: .routine, title: title, start: start, detail: detail, message: message)
        }
        func deep(_ number: Int, _ start: Int, _ project: String?, _ detail: String = "") -> Block {
            Block(id: "deep-\(number)", kind: .deepWork, title: "Deep Work \(number)", start: start, detail: detail, message: "Start Deep Work \(number)", project: project)
        }
        return [
            routine("fajr", "Fajr", 330, "Morning rituals", "It's time for the Fajr prayer"),
            routine("sleep", "Sleep", 390, "", "It's time to go to sleep"),
            routine("dhuhr", "Dhuhr", 750, "Bath, lunch", "It's time for the Dhuhr prayer"),
            deep(1, 870, "marketing"),
            routine("asr", "Asr", 930, "Tea break", "It's time for the Asr prayer"),
            deep(2, 960, "marketing"),
            routine("maghrib", "Maghrib", 1020, "Snack, walk, family", "It's time for the Maghrib prayer"),
            deep(3, 1140, "clients"),
            deep(4, 1215, "clients"),
            routine("esha", "Esha", 1290, "Dinner, meetings, family", "It's time for the Esha prayer"),
            deep(5, 1380, "product"),
            deep(6, 1455, "product"),
            deep(7, 1530, "product"),
            deep(8, 1605, "product"),
            deep(9, 1635, "learning"),
            deep(10, 1710, nil, "Closing rituals, reading a book"),
        ]
    }()
}
