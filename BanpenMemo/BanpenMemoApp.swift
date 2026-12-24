import SwiftUI
import PhotosUI
import UIKit
import UniformTypeIdentifiers

// 修车管家 v1.1（第二版，原钣喷维修备忘录）
// 新增：App 图标、项目联想索引、钣喷+机修+美容预设库、多照片（拍照/相册多选）、
// 欠款记清（定金/已收/欠款/收款方式）、备注+颜色色号、预计交车、
// 数据备份导出/导入（含照片）、导出 CSV、本车历史汇总、列表快捷拨打/推进状态。
// 旧版 repairs.json 向后兼容：新字段全部 decodeIfPresent 给默认值。

@main
struct BanpenMemoApp: App {
    var body: some Scene {
        WindowGroup { ContentView() }
    }
}

func money(_ v: Double) -> String {
    if v == v.rounded() { return "¥\(Int(v))" }
    return String(format: "¥%.2f", v)
}

// MARK: - 数据模型（向后兼容旧数据）

struct RepairItem: Codable, Identifiable {
    var id = UUID()
    var part: String = ""
    var name: String = ""
    var price: Double = 0

    enum CodingKeys: String, CodingKey { case id, part, name, price }

    init() {}
    init(part: String, name: String, price: Double) {
        self.part = part
        self.name = name
        self.price = price
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        part = try c.decodeIfPresent(String.self, forKey: .part) ?? ""
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? ""
        price = try c.decodeIfPresent(Double.self, forKey: .price) ?? 0
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(part, forKey: .part)
        try c.encode(name, forKey: .name)
        try c.encode(price, forKey: .price)
    }
}

struct Repair: Codable, Identifiable {
    var id = UUID()
    var plate: String = ""
    var model: String = ""
    var mileage: String = ""
    var customer: String = ""
    var phone: String = ""
    var date: Date = Date()
    var status: String = "待修"
    var paid: Bool = false          // 旧版字段，保留兼容
    var items: [RepairItem] = []
    // 第二版新增字段
    var colorCode: String = ""      // 颜色 / 色号
    var note: String = ""           // 备注
    var deposit: Double = 0         // 定金
    var received: Double = 0        // 定金之外已收（尾款等）
    var payMethod: String = "微信"   // 微信/支付宝/现金/保险/其他
    var dueDate: Date? = nil        // 预计交车日期
    var photos: [String] = []       // 照片文件名，文件存在 Documents/photos/

    var total: Double { items.reduce(0) { $0 + $1.price } }
    var paidAmount: Double { deposit + received }
    /// 欠款：旧记录 paid=true 且没记金额的，按已结清处理（欠款 0）
    var owed: Double {
        if paid && paidAmount == 0 { return 0 }
        return max(total - paidAmount, 0)
    }
    var isSettled: Bool { total > 0 && owed <= 0 }

    enum CodingKeys: String, CodingKey {
        case id, plate, model, mileage, customer, phone, date, status, paid, items
        case colorCode, note, deposit, received, payMethod, dueDate, photos
    }

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        plate = try c.decodeIfPresent(String.self, forKey: .plate) ?? ""
        model = try c.decodeIfPresent(String.self, forKey: .model) ?? ""
        mileage = try c.decodeIfPresent(String.self, forKey: .mileage) ?? ""
        customer = try c.decodeIfPresent(String.self, forKey: .customer) ?? ""
        phone = try c.decodeIfPresent(String.self, forKey: .phone) ?? ""
        date = try c.decodeIfPresent(Date.self, forKey: .date) ?? Date()
        status = try c.decodeIfPresent(String.self, forKey: .status) ?? "待修"
        paid = try c.decodeIfPresent(Bool.self, forKey: .paid) ?? false
        items = try c.decodeIfPresent([RepairItem].self, forKey: .items) ?? []
        colorCode = try c.decodeIfPresent(String.self, forKey: .colorCode) ?? ""
        note = try c.decodeIfPresent(String.self, forKey: .note) ?? ""
        deposit = try c.decodeIfPresent(Double.self, forKey: .deposit) ?? 0
        received = try c.decodeIfPresent(Double.self, forKey: .received) ?? 0
        payMethod = try c.decodeIfPresent(String.self, forKey: .payMethod) ?? "微信"
        dueDate = try c.decodeIfPresent(Date.self, forKey: .dueDate)
        photos = try c.decodeIfPresent([String].self, forKey: .photos) ?? []
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(plate, forKey: .plate)
        try c.encode(model, forKey: .model)
        try c.encode(mileage, forKey: .mileage)
        try c.encode(customer, forKey: .customer)
        try c.encode(phone, forKey: .phone)
        try c.encode(date, forKey: .date)
        try c.encode(status, forKey: .status)
        try c.encode(paid, forKey: .paid)
        try c.encode(items, forKey: .items)
        try c.encode(colorCode, forKey: .colorCode)
        try c.encode(note, forKey: .note)
        try c.encode(deposit, forKey: .deposit)
        try c.encode(received, forKey: .received)
        try c.encode(payMethod, forKey: .payMethod)
        try c.encodeIfPresent(dueDate, forKey: .dueDate)
        try c.encode(photos, forKey: .photos)
    }
}

// MARK: - 预设项目库（钣喷 + 机修 + 美容，价格为常见小店价，界面可改）

struct PresetItem: Identifiable {
    let category: String
    let part: String
    let name: String
    let price: Double
    let keywords: String
    var id: String { category + "|" + part + "|" + name }

    init(_ category: String, _ part: String, _ name: String, _ price: Double, _ keywords: String) {
        self.category = category
        self.part = part
        self.name = name
        self.price = price
        self.keywords = keywords
    }
}

enum PresetCatalog {
    static let all: [PresetItem] = [
        // 钣喷
        .init("钣喷", "前保险杠", "喷漆", 400, "前保 保险杠 前杠"),
        .init("钣喷", "后保险杠", "喷漆", 400, "后保 保险杠 后杠"),
        .init("钣喷", "前保险杠", "钣金喷漆", 600, "前保 保险杠 钣金"),
        .init("钣喷", "后保险杠", "钣金喷漆", 600, "后保 保险杠 钣金"),
        .init("钣喷", "前保险杠", "更换（工时）", 200, "前保 保险杠 更换"),
        .init("钣喷", "后保险杠", "更换（工时）", 200, "后保 保险杠 更换"),
        .init("钣喷", "左前门", "喷漆", 450, "车门 前门 左门"),
        .init("钣喷", "右前门", "喷漆", 450, "车门 前门 右门"),
        .init("钣喷", "左后门", "喷漆", 450, "车门 后门 左门"),
        .init("钣喷", "右后门", "喷漆", 450, "车门 后门 右门"),
        .init("钣喷", "左前门", "钣金喷漆", 650, "车门 前门 钣金"),
        .init("钣喷", "右前门", "钣金喷漆", 650, "车门 前门 钣金"),
        .init("钣喷", "左后门", "钣金喷漆", 650, "车门 后门 钣金"),
        .init("钣喷", "右后门", "钣金喷漆", 650, "车门 后门 钣金"),
        .init("钣喷", "左前叶子板", "喷漆", 400, "叶子板 翼子板 前翼"),
        .init("钣喷", "右前叶子板", "喷漆", 400, "叶子板 翼子板 前翼"),
        .init("钣喷", "左后叶子板", "喷漆", 500, "叶子板 翼子板 后翼"),
        .init("钣喷", "右后叶子板", "喷漆", 500, "叶子板 翼子板 后翼"),
        .init("钣喷", "机盖", "喷漆", 600, "机盖 引擎盖 前盖"),
        .init("钣喷", "机盖", "钣金喷漆", 800, "机盖 引擎盖 钣金"),
        .init("钣喷", "车顶", "喷漆", 800, "车顶 顶棚"),
        .init("钣喷", "后备箱盖", "喷漆", 500, "后备箱 尾盖 后盖"),
        .init("钣喷", "侧裙", "喷漆（单侧）", 300, "侧裙 门槛"),
        .init("钣喷", "后视镜", "喷漆", 150, "后视镜 倒车镜 镜壳"),
        .init("钣喷", "A柱", "喷漆", 300, "A柱 前柱"),
        .init("钣喷", "B柱", "喷漆", 300, "B柱 中柱"),
        .init("钣喷", "C柱", "喷漆", 350, "C柱 后柱"),
        .init("钣喷", "局部", "补漆", 200, "局部 补漆 点补 小补"),
        .init("钣喷", "凹陷", "无痕凹陷修复", 300, "凹陷 坑 无痕 凹坑"),
        .init("钣喷", "单处", "钣金修复", 300, "钣金 整形 敲"),
        .init("钣喷", "全车", "全车喷漆", 4500, "全车 整车 大喷"),
        .init("钣喷", "半车", "半车喷漆", 2500, "半车"),
        .init("钣喷", "轮毂", "轮毂修复", 200, "轮毂 钢圈 刮伤"),
        .init("钣喷", "轮毂", "轮毂喷漆", 250, "轮毂 钢圈 改色"),
        .init("钣喷", "大灯", "大灯翻新", 200, "大灯 灯罩 发黄 抛光"),
        .init("钣喷", "大灯", "更换（工时）", 150, "大灯 更换"),
        .init("钣喷", "尾灯", "更换（工时）", 80, "尾灯 更换"),
        .init("钣喷", "前挡风玻璃", "更换（工时）", 300, "玻璃 前挡 风挡"),
        .init("钣喷", "车门玻璃", "更换（工时）", 200, "玻璃 车窗"),
        .init("钣喷", "中网", "更换", 100, "中网 格栅"),
        .init("钣喷", "雨刮", "更换", 50, "雨刮 雨刷"),
        // 机修
        .init("机修", "发动机", "小保养（换机油机滤）", 350, "保养 机油 机滤 小保"),
        .init("机修", "发动机", "大保养", 800, "保养 大保 全套油水"),
        .init("机修", "空气滤芯", "更换", 80, "空滤 空气格"),
        .init("机修", "空调滤芯", "更换", 80, "空调滤 空调格"),
        .init("机修", "火花塞", "更换（4支）", 320, "火花塞 点火 抖动"),
        .init("机修", "点火线圈", "更换（单支）", 250, "点火线圈 高压包 缺缸"),
        .init("机修", "前刹车片", "更换", 350, "刹车 制动 刹车片 前片"),
        .init("机修", "后刹车片", "更换", 300, "刹车 制动 刹车片 后片"),
        .init("机修", "刹车盘", "更换（单只）", 300, "刹车盘 制动盘"),
        .init("机修", "刹车油", "更换", 200, "刹车油 制动液"),
        .init("机修", "变速箱油", "更换", 600, "变速箱 波箱油 AT油"),
        .init("机修", "防冻液", "更换", 250, "防冻液 冷却液 水箱水"),
        .init("机修", "电瓶", "更换", 450, "电瓶 蓄电池 打不着火"),
        .init("机修", "发电机", "更换", 800, "发电机 充电 不发电"),
        .init("机修", "起动机", "更换", 700, "起动机 马达 启动"),
        .init("机修", "空调", "加氟", 200, "空调 氟 制冷 不凉 冷媒"),
        .init("机修", "空调", "清洗", 300, "空调 清洗 异味 蒸发箱"),
        .init("机修", "空调压缩机", "更换", 1500, "空调 压缩机 泵头"),
        .init("机修", "四轮", "四轮定位", 200, "定位 跑偏 吃胎"),
        .init("机修", "轮胎", "动平衡（4轮）", 120, "动平衡 抖动 轮胎"),
        .init("机修", "轮胎", "补胎", 50, "补胎 扎钉 漏气"),
        .init("机修", "轮胎", "换胎（单条工时）", 50, "换胎 轮胎 倒胎"),
        .init("机修", "前减震", "更换（单支）", 450, "减震 避震 漏油"),
        .init("机修", "后减震", "更换（单支）", 400, "减震 避震 漏油"),
        .init("机修", "下摆臂", "更换", 450, "下摆臂 摆臂 悬挂"),
        .init("机修", "球头", "更换", 250, "球头 悬挂 异响"),
        .init("机修", "平衡杆胶套", "更换", 200, "平衡杆 胶套 异响"),
        .init("机修", "转向拉杆", "更换", 300, "拉杆 转向 方向"),
        .init("机修", "方向机", "维修", 1200, "方向机 转向 漏油"),
        .init("机修", "水泵", "更换", 600, "水泵 漏水 高温"),
        .init("机修", "节温器", "更换", 300, "节温器 恒温器 水温"),
        .init("机修", "散热器", "更换", 700, "散热器 水箱 漏水"),
        .init("机修", "正时皮带", "更换", 900, "正时 皮带 时规"),
        .init("机修", "附件皮带", "更换", 250, "皮带 发电机皮带"),
        .init("机修", "节气门", "清洗", 200, "节气门 积碳 怠速"),
        .init("机修", "喷油嘴", "清洗", 300, "喷油嘴 积碳 油路"),
        .init("机修", "氧传感器", "更换", 400, "氧传感器 故障灯 油耗"),
        .init("机修", "燃油泵", "更换", 700, "燃油泵 汽油泵 油泵"),
        .init("机修", "离合器", "更换", 1500, "离合器 三件套 手动挡"),
        .init("机修", "排气管", "维修", 300, "排气 消声器 三元"),
        .init("机修", "轮毂轴承", "更换", 450, "轴承 轮毂 嗡嗡响"),
        .init("机修", "半轴", "更换", 600, "半轴 球笼 异响"),
        .init("机修", "机脚胶", "更换", 400, "机脚 发动机支架 抖动"),
        .init("机修", "全车", "故障诊断", 100, "诊断 电脑 故障码 读码"),
        // 美容
        .init("美容", "全车", "洗车", 40, "洗车 精洗"),
        .init("美容", "全车", "打蜡", 200, "打蜡 蜡"),
        .init("美容", "漆面", "抛光", 300, "抛光 划痕 镜面"),
        .init("美容", "全车", "镀晶", 1200, "镀晶 镀膜"),
        .init("美容", "内饰", "内饰清洗", 400, "内饰 清洗 座椅"),
        .init("美容", "发动机舱", "清洗", 150, "机舱 清洗"),
        .init("美容", "玻璃", "贴膜（全车）", 1200, "贴膜 太阳膜 隔热膜"),
        .init("美容", "玻璃", "太阳膜（单窗）", 150, "贴膜 太阳膜"),
        .init("美容", "座椅", "座椅套安装", 200, "座椅套 套子"),
        .init("美容", "行车记录仪", "安装", 150, "记录仪 安装"),
        .init("美容", "倒车影像", "安装", 400, "倒车影像 摄像头"),
        .init("美容", "导航大屏", "安装", 500, "大屏 导航 中控"),
    ]

    /// 常用快捷项目（快捷添加区默认展示）
    static let commonNames = ["小保养（换机油机滤）", "补漆", "前刹车片", "加氟", "补胎", "洗车", "故障诊断"]

    static var common: [PresetItem] {
        // 前保险杠喷漆 + 几个高频项，找不到就取前 8 个
        var picked: [PresetItem] = []
        if let first = all.first { picked.append(first) }
        for name in commonNames {
            if let hit = all.first(where: { $0.name == name || $0.part == name }),
               !picked.contains(where: { $0.id == hit.id }) {
                picked.append(hit)
            }
        }
        return Array(picked.prefix(8))
    }

    /// 打一个字就索引：按项目名/部位/关键词/分类包含匹配，名称开头匹配排前面
    static func search(_ query: String) -> [PresetItem] {
        let q = query.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return [] }
        let hits = all.filter {
            $0.name.contains(q) || $0.part.contains(q) || $0.keywords.contains(q) || $0.category.contains(q)
        }
        return hits.sorted { a, b in
            let aScore = (a.name.hasPrefix(q) ? 0 : a.part.hasPrefix(q) ? 1 : 2)
            let bScore = (b.name.hasPrefix(q) ? 0 : b.part.hasPrefix(q) ? 1 : 2)
            if aScore != bScore { return aScore < bScore }
            return a.part < b.part
        }
    }
}

// MARK: - 照片存储（压缩后存 Documents/photos/，维修单只存文件名）

enum PhotoStore {
    static var directory: URL {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let dir = docs.appendingPathComponent("photos", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    /// 压缩保存，返回文件名；失败返回 nil
    static func save(_ image: UIImage) -> String? {
        let maxSide: CGFloat = 1600
        var img = image
        let longest = max(image.size.width, image.size.height)
        if longest > maxSide {
            let scale = maxSide / longest
            let newSize = CGSize(width: image.size.width * scale, height: image.size.height * scale)
            let renderer = UIGraphicsImageRenderer(size: newSize)
            img = renderer.image { _ in image.draw(in: CGRect(origin: .zero, size: newSize)) }
        }
        guard let data = img.jpegData(compressionQuality: 0.7) else { return nil }
        let name = UUID().uuidString + ".jpg"
        do {
            try data.write(to: directory.appendingPathComponent(name))
            return name
        } catch {
            return nil
        }
    }

    static func image(named name: String) -> UIImage? {
        UIImage(contentsOfFile: directory.appendingPathComponent(name).path)
    }

    static func deleteFile(named name: String) {
        try? FileManager.default.removeItem(at: directory.appendingPathComponent(name))
    }

    static func write(data: Data, named name: String) {
        // 只接受纯文件名，防止备份文件里带路径
        let safe = (name as NSString).lastPathComponent
        guard !safe.isEmpty else { return }
        try? data.write(to: directory.appendingPathComponent(safe))
    }
}

// MARK: - 数据存储 / 备份

struct BackupFile: Codable {
    var version: Int = 2
    var exportedAt: Date = Date()
    var repairs: [Repair] = []
    var photos: [String: String] = [:]   // 文件名 -> base64
}

final class Store: ObservableObject {
    @Published var repairs: [Repair] = [] { didSet { save() } }
    private var url: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("repairs.json")
    }

    init() {
        if let data = try? Data(contentsOf: url),
           let list = try? JSONDecoder().decode([Repair].self, from: data) {
            repairs = list
        }
    }

    func save() {
        if let data = try? JSONEncoder().encode(repairs) {
            try? data.write(to: url)
        }
    }

    func delete(_ repair: Repair) {
        for name in repair.photos { PhotoStore.deleteFile(named: name) }
        repairs.removeAll { $0.id == repair.id }
    }

    // 导出备份 JSON（含照片 base64），写到临时文件供分享
    func makeBackupFile() -> URL? {
        var backup = BackupFile()
        backup.repairs = repairs
        for repair in repairs {
            for name in repair.photos where backup.photos[name] == nil {
                let fileURL = PhotoStore.directory.appendingPathComponent(name)
                if let data = try? Data(contentsOf: fileURL) {
                    backup.photos[name] = data.base64EncodedString()
                }
            }
        }
        guard let data = try? JSONEncoder().encode(backup) else { return nil }
        let fmt = DateFormatter()
        fmt.dateFormat = "yyyyMMdd-HHmm"
        let fileURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("修车管家备份-\(fmt.string(from: Date())).json")
        do {
            try data.write(to: fileURL)
            return fileURL
        } catch {
            return nil
        }
    }

    // 导入备份：按 id 合并（同 id 以备份为准覆盖，新 id 追加），照片写回 photos/
    // 返回 (新增数, 覆盖数)，失败返回 nil
    func importBackup(from fileURL: URL) -> (added: Int, updated: Int)? {
        let scoped = fileURL.startAccessingSecurityScopedResource()
        defer { if scoped { fileURL.stopAccessingSecurityScopedResource() } }
        guard let data = try? Data(contentsOf: fileURL) else { return nil }

        var imported: [Repair] = []
        if let backup = try? JSONDecoder().decode(BackupFile.self, from: data) {
            imported = backup.repairs
            for (name, base64) in backup.photos {
                if let photoData = Data(base64Encoded: base64) {
                    PhotoStore.write(data: photoData, named: name)
                }
            }
        } else if let list = try? JSONDecoder().decode([Repair].self, from: data) {
            imported = list   // 兼容直接导入 repairs.json 数组
        } else {
            return nil
        }

        var added = 0
        var updated = 0
        var merged = repairs
        for item in imported {
            if let idx = merged.firstIndex(where: { $0.id == item.id }) {
                merged[idx] = item
                updated += 1
            } else {
                merged.append(item)
                added += 1
            }
        }
        repairs = merged
        return (added, updated)
    }

    // 导出 CSV 表格（带 BOM，Excel 打开中文不乱码）
    func makeCSVFile() -> URL? {
        func esc(_ s: String) -> String {
            "\"" + s.replacingOccurrences(of: "\"", with: "\"\"") + "\""
        }
        let fmt = DateFormatter()
        fmt.dateFormat = "yyyy-MM-dd"
        var lines = ["进厂日期,预计交车,车牌,车型,公里数,颜色色号,客户,电话,维修项目,合计,定金,已收,欠款,收款方式,状态,备注"]
        for r in repairs.sorted(by: { $0.date > $1.date }) {
            let itemsText = r.items.map { "\($0.part)\($0.name) \(money($0.price))" }.joined(separator: "；")
            let row = [
                fmt.string(from: r.date),
                r.dueDate.map { fmt.string(from: $0) } ?? "",
                r.plate, r.model, r.mileage, r.colorCode, r.customer, r.phone,
                itemsText,
                String(format: "%.0f", r.total),
                String(format: "%.0f", r.deposit),
                String(format: "%.0f", r.received),
                String(format: "%.0f", r.owed),
                r.payMethod, r.status, r.note
            ].map(esc).joined(separator: ",")
            lines.append(row)
        }
        let csv = "\u{FEFF}" + lines.joined(separator: "\n")
        let fileFmt = DateFormatter()
        fileFmt.dateFormat = "yyyyMMdd-HHmm"
        let fileURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("修车管家维修记录-\(fileFmt.string(from: Date())).csv")
        do {
            try csv.write(to: fileURL, atomically: true, encoding: .utf8)
            return fileURL
        } catch {
            return nil
        }
    }
}

struct ExportFile: Identifiable {
    let id = UUID()
    let title: String
    let url: URL
}

// MARK: - 首页列表

struct ContentView: View {
    @StateObject var store = Store()
    @State var query = ""
    @State var editing: Repair?
    @State var showNew = false
    @State var exportFile: ExportFile?
    @State var showImporter = false
    @State var alertMessage: String?

    let statuses = ["待修", "维修中", "已完工", "已交车"]

    var filtered: [Repair] {
        let q = query.trimmingCharacters(in: .whitespaces).uppercased()
        let list = store.repairs.sorted { $0.date > $1.date }
        return q.isEmpty ? list : list.filter {
            $0.plate.uppercased().contains(q) || $0.customer.contains(query) || $0.phone.contains(query)
        }
    }

    var totalOwed: Double { store.repairs.reduce(0) { $0 + $1.owed } }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    HStack {
                        stat("在修", "\(store.repairs.filter { $0.status == "维修中" }.count) 台")
                        stat("待交车", "\(store.repairs.filter { $0.status == "已完工" }.count) 台")
                        stat("未收款", money(totalOwed))
                    }
                }
                ForEach(filtered) { r in
                    Button { editing = r } label: { rowView(r) }
                        .buttonStyle(.plain)
                        .swipeActions(edge: .leading, allowsFullSwipe: false) {
                            if let next = nextStatus(of: r.status) {
                                Button {
                                    advanceStatus(of: r)
                                } label: {
                                    Label(next, systemImage: "arrow.right.circle")
                                }
                                .tint(.blue)
                            }
                            if !r.phone.isEmpty {
                                Button {
                                    call(r.phone)
                                } label: {
                                    Label("拨打", systemImage: "phone.fill")
                                }
                                .tint(.green)
                            }
                        }
                        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                            Button(role: .destructive) {
                                store.delete(r)
                            } label: {
                                Label("删除", systemImage: "trash")
                            }
                        }
                }
            }
            .navigationTitle("修车管家")
            .searchable(text: $query, prompt: "输入车牌 / 客户 / 电话搜索")
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Menu {
                        Button {
                            if let url = store.makeBackupFile() {
                                exportFile = ExportFile(title: "导出备份（含照片）", url: url)
                            } else {
                                alertMessage = "备份生成失败，请重试"
                            }
                        } label: {
                            Label("导出备份（含照片）", systemImage: "square.and.arrow.up")
                        }
                        Button {
                            showImporter = true
                        } label: {
                            Label("导入备份恢复", systemImage: "square.and.arrow.down")
                        }
                        Button {
                            if let url = store.makeCSVFile() {
                                exportFile = ExportFile(title: "导出表格 CSV", url: url)
                            } else {
                                alertMessage = "表格生成失败，请重试"
                            }
                        } label: {
                            Label("导出表格 CSV", systemImage: "tablecells")
                        }
                    } label: {
                        Image(systemName: "ellipsis.circle")
                    }
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button { showNew = true } label: { Image(systemName: "plus") }
                }
            }
            .sheet(isPresented: $showNew) {
                EditView(repair: Repair(), allRepairs: store.repairs) { store.repairs.append($0) }
            }
            .sheet(item: $editing) { r in
                EditView(repair: r, allRepairs: store.repairs) { updated in
                    if let i = store.repairs.firstIndex(where: { $0.id == updated.id }) {
                        store.repairs[i] = updated
                    }
                }
            }
            .sheet(item: $exportFile) { file in
                VStack(spacing: 16) {
                    Text(file.title).font(.headline)
                    Text(file.url.lastPathComponent)
                        .font(.caption).foregroundStyle(.secondary)
                    ShareLink(item: file.url) {
                        Label("分享 / 保存到文件 / 发微信", systemImage: "square.and.arrow.up")
                            .font(.body)
                            .padding(.horizontal, 20).padding(.vertical, 12)
                            .background(Color.blue.opacity(0.12))
                            .cornerRadius(10)
                    }
                    Text("建议定期导出一份备份存好，换手机或误删 App 时用「导入备份恢复」就能找回记录和照片。")
                        .font(.caption).foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
                .padding()
                .presentationDetents([.medium])
            }
            .fileImporter(isPresented: $showImporter, allowedContentTypes: [.json]) { result in
                switch result {
                case .success(let url):
                    if let outcome = store.importBackup(from: url) {
                        alertMessage = "导入完成：新增 \(outcome.added) 条，更新 \(outcome.updated) 条"
                    } else {
                        alertMessage = "导入失败：这不是本 App 的备份文件"
                    }
                case .failure:
                    alertMessage = "导入取消或文件读取失败"
                }
            }
            .alert("提示", isPresented: Binding(
                get: { alertMessage != nil },
                set: { if !$0 { alertMessage = nil } }
            )) {
                Button("好", role: .cancel) { alertMessage = nil }
            } message: {
                Text(alertMessage ?? "")
            }
        }
    }

    func rowView(_ r: Repair) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(r.plate).font(.headline)
                Text(r.model).foregroundStyle(.secondary)
                if !r.photos.isEmpty {
                    Label("\(r.photos.count)", systemImage: "photo")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Text(money(r.total)).font(.headline)
            }
            HStack(spacing: 6) {
                Text(r.status).font(.caption)
                    .padding(.horizontal, 6).padding(.vertical, 2)
                    .background(Color.blue.opacity(0.15)).cornerRadius(4)
                if r.isSettled {
                    Text("已结清").font(.caption).foregroundStyle(.green)
                } else if r.owed > 0 {
                    Text(r.paidAmount > 0 ? "欠 \(money(r.owed))" : "未收款")
                        .font(.caption).foregroundStyle(.red)
                }
                Text(r.customer).font(.caption).foregroundStyle(.secondary)
                Spacer()
                if let due = r.dueDate, r.status != "已交车" {
                    Text("交车 \(due, format: .dateTime.month().day())")
                        .font(.caption)
                        .foregroundStyle(due < Calendar.current.startOfDay(for: Date()) ? .red : .secondary)
                } else {
                    Text(r.date, style: .date).font(.caption).foregroundStyle(.secondary)
                }
            }
            if !r.items.isEmpty {
                Text(r.items.map { "\($0.part)\($0.name)" }.joined(separator: "、"))
                    .font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
        }
    }

    func stat(_ label: String, _ value: String) -> some View {
        VStack {
            Text(value).font(.title3).bold().lineLimit(1).minimumScaleFactor(0.7)
            Text(label).font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
    }

    func nextStatus(of status: String) -> String? {
        guard let idx = statuses.firstIndex(of: status), idx + 1 < statuses.count else { return nil }
        return statuses[idx + 1]
    }

    func advanceStatus(of repair: Repair) {
        guard let next = nextStatus(of: repair.status),
              let idx = store.repairs.firstIndex(where: { $0.id == repair.id }) else { return }
        store.repairs[idx].status = next
    }

    func call(_ phone: String) {
        let digits = phone.filter { $0.isNumber || $0 == "+" }
        if let url = URL(string: "tel://\(digits)") {
            UIApplication.shared.open(url)
        }
    }
}

// MARK: - 维修项目行（打一个字，下方自动索引联想，点选填入）

struct ItemRow: View {
    @Binding var item: RepairItem
    @State var dismissedQuery: String

    init(item: Binding<RepairItem>) {
        _item = item
        // 打开已有项目时不立刻弹联想列表，用户改字后才索引
        let initial = item.wrappedValue.name.isEmpty ? item.wrappedValue.part : item.wrappedValue.name
        _dismissedQuery = State(initialValue: initial.trimmingCharacters(in: .whitespaces))
    }

    var query: String {
        let q = item.name.isEmpty ? item.part : item.name
        return q.trimmingCharacters(in: .whitespaces)
    }

    var suggestions: [PresetItem] {
        guard !query.isEmpty, query != dismissedQuery else { return [] }
        let hits = PresetCatalog.search(query).filter {
            !($0.part == item.part && $0.name == item.name)
        }
        return Array(hits.prefix(6))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                TextField("部位", text: $item.part)
                    .frame(width: 92)
                TextField("项目（打字有联想）", text: $item.name)
                TextField("价格", value: $item.price, format: .number)
                    .keyboardType(.decimalPad)
                    .frame(width: 72)
                    .multilineTextAlignment(.trailing)
            }
            ForEach(suggestions) { preset in
                Button {
                    item.part = preset.part
                    item.name = preset.name
                    item.price = preset.price
                    dismissedQuery = preset.name
                } label: {
                    HStack {
                        Text("\(preset.category) · \(preset.part)\(preset.name)")
                            .font(.subheadline)
                        Spacer()
                        Text(money(preset.price))
                            .font(.subheadline).foregroundStyle(.secondary)
                        Image(systemName: "arrow.up.left.circle")
                            .foregroundStyle(.blue)
                    }
                    .padding(.vertical, 4)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
    }
}

struct PhotoRef: Identifiable {
    let id: String
}

struct PhotoDetailView: View {
    let name: String
    @Environment(\.dismiss) var dismiss

    var body: some View {
        NavigationStack {
            Group {
                if let img = PhotoStore.image(named: name) {
                    Image(uiImage: img)
                        .resizable()
                        .scaledToFit()
                } else {
                    Text("照片文件不存在").foregroundStyle(.secondary)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color.black)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭") { dismiss() }
                }
            }
        }
    }
}

// MARK: - 编辑维修单

struct EditView: View {
    @Environment(\.dismiss) var dismiss
    @State var repair: Repair
    var allRepairs: [Repair] = []
    var onSave: (Repair) -> Void
    @State var originalPhotos: [String]

    init(repair: Repair, allRepairs: [Repair] = [], onSave: @escaping (Repair) -> Void) {
        _repair = State(initialValue: repair)
        self.allRepairs = allRepairs
        self.onSave = onSave
        _originalPhotos = State(initialValue: repair.photos)
    }

    @State var pickerItems: [PhotosPickerItem] = []
    @State var showCamera = false
    @State var selectedPhoto: PhotoRef?
    @State var quickQuery = ""

    let statuses = ["待修", "维修中", "已完工", "已交车"]
    let payMethods = ["微信", "支付宝", "现金", "保险", "其他"]

    var history: [Repair] {
        let plate = repair.plate.trimmingCharacters(in: .whitespaces).uppercased()
        guard !plate.isEmpty else { return [] }
        return allRepairs
            .filter { $0.id != repair.id && $0.plate.uppercased() == plate }
            .sorted { $0.date > $1.date }
    }

    var historyOwed: Double { history.reduce(0) { $0 + $1.owed } }

    var body: some View {
        NavigationStack {
            Form {
                Section("车辆信息") {
                    TextField("车牌号", text: $repair.plate)
                    TextField("车型", text: $repair.model)
                    TextField("公里数", text: $repair.mileage).keyboardType(.numberPad)
                    TextField("颜色 / 色号（补漆对色用）", text: $repair.colorCode)
                    DatePicker("进厂日期", selection: $repair.date, displayedComponents: .date)
                    Toggle("设置预计交车日期", isOn: Binding(
                        get: { repair.dueDate != nil },
                        set: { on in
                            repair.dueDate = on
                                ? (repair.dueDate ?? Calendar.current.date(byAdding: .day, value: 3, to: repair.date) ?? repair.date)
                                : nil
                        }
                    ))
                    if repair.dueDate != nil {
                        DatePicker("预计交车", selection: Binding(
                            get: { repair.dueDate ?? repair.date },
                            set: { repair.dueDate = $0 }
                        ), displayedComponents: .date)
                    }
                }

                Section("客户") {
                    TextField("姓名", text: $repair.customer)
                    HStack {
                        TextField("电话", text: $repair.phone).keyboardType(.phonePad)
                        if !repair.phone.isEmpty {
                            Button {
                                let digits = repair.phone.filter { $0.isNumber || $0 == "+" }
                                if let url = URL(string: "tel://\(digits)") {
                                    UIApplication.shared.open(url)
                                }
                            } label: {
                                Image(systemName: "phone.fill").foregroundStyle(.green)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                Section("维修项目（打一个字就有联想，点选自动填）") {
                    ForEach($repair.items) { $item in
                        ItemRow(item: $item)
                    }
                    .onDelete { repair.items.remove(atOffsets: $0) }
                    Button("手动添加一项") { repair.items.append(RepairItem()) }
                    HStack {
                        Text("合计")
                        Spacer()
                        Text(money(repair.total)).bold()
                    }
                }

                Section("快捷添加（钣喷 / 机修 / 美容）") {
                    TextField("搜项目，如：喷漆 / 刹车 / 保养 / 空调", text: $quickQuery)
                    if quickQuery.trimmingCharacters(in: .whitespaces).isEmpty {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                ForEach(PresetCatalog.common) { preset in
                                    Button {
                                        repair.items.append(RepairItem(part: preset.part, name: preset.name, price: preset.price))
                                    } label: {
                                        Text("＋ \(preset.part)\(preset.name) \(money(preset.price))")
                                            .font(.caption)
                                            .padding(.horizontal, 10).padding(.vertical, 6)
                                            .background(Color.blue.opacity(0.12))
                                            .cornerRadius(14)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            .padding(.vertical, 2)
                        }
                    } else {
                        ForEach(Array(PresetCatalog.search(quickQuery).prefix(10))) { preset in
                            Button {
                                repair.items.append(RepairItem(part: preset.part, name: preset.name, price: preset.price))
                                quickQuery = ""
                            } label: {
                                HStack {
                                    Text("\(preset.category) · \(preset.part)\(preset.name)")
                                    Spacer()
                                    Text(money(preset.price)).foregroundStyle(.secondary)
                                    Image(systemName: "plus.circle.fill").foregroundStyle(.blue)
                                }
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                Section("照片（可多存：进厂损伤、施工、完工都拍）") {
                    if !repair.photos.isEmpty {
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 76), spacing: 8)], spacing: 8) {
                            ForEach(repair.photos, id: \.self) { name in
                                ZStack(alignment: .topTrailing) {
                                    Button {
                                        selectedPhoto = PhotoRef(id: name)
                                    } label: {
                                        thumb(named: name)
                                    }
                                    .buttonStyle(.plain)
                                    Button {
                                        repair.photos.removeAll { $0 == name }
                                    } label: {
                                        Image(systemName: "xmark.circle.fill")
                                            .foregroundStyle(.white, .red)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                        .padding(.vertical, 4)
                    }
                    HStack(spacing: 20) {
                        if UIImagePickerController.isSourceTypeAvailable(.camera) {
                            Button {
                                showCamera = true
                            } label: {
                                Label("拍照", systemImage: "camera.fill")
                            }
                            .buttonStyle(.plain)
                        }
                        PhotosPicker(selection: $pickerItems, maxSelectionCount: 20, matching: .images) {
                            Label("相册多选", systemImage: "photo.on.rectangle.angled")
                        }
                    }
                    Text("点照片看大图，右上角 × 移除；改完记得点右上角保存。")
                        .font(.caption).foregroundStyle(.secondary)
                }

                Section("收款") {
                    HStack {
                        Text("应收合计")
                        Spacer()
                        Text(money(repair.total)).bold()
                    }
                    HStack {
                        Text("定金")
                        Spacer()
                        TextField("0", value: $repair.deposit, format: .number)
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing)
                            .frame(width: 110)
                    }
                    HStack {
                        Text("已收（尾款等）")
                        Spacer()
                        TextField("0", value: $repair.received, format: .number)
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing)
                            .frame(width: 110)
                    }
                    HStack {
                        Text("还欠")
                        Spacer()
                        Text(money(repair.owed))
                            .bold()
                            .foregroundStyle(repair.owed > 0 ? .red : .green)
                    }
                    Picker("收款方式", selection: $repair.payMethod) {
                        ForEach(payMethods, id: \.self) { Text($0) }
                    }
                    if repair.owed > 0 {
                        Button("一键收清（尾款 \(money(repair.owed))）") {
                            repair.received = max(repair.total - repair.deposit, 0)
                            repair.paid = true
                        }
                    } else if repair.isSettled {
                        Label("已结清", systemImage: "checkmark.circle.fill")
                            .foregroundStyle(.green)
                        if repair.paid && repair.paidAmount == 0 {
                            Text("旧记录标记为已收款；如需记清金额，直接填上面的定金/已收即可。")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }

                Section("状态与备注") {
                    Picker("状态", selection: $repair.status) {
                        ForEach(statuses, id: \.self) { Text($0) }
                    }
                    TextField("备注（客户要求、注意事项等）", text: $repair.note, axis: .vertical)
                        .lineLimit(3...6)
                }

                if !history.isEmpty {
                    Section("本车历史（同车牌）") {
                        HStack {
                            Text("之前来过 \(history.count) 次")
                            Spacer()
                            Text("累计 \(money(history.reduce(0) { $0 + $1.total }))")
                                .foregroundStyle(.secondary)
                        }
                        if historyOwed > 0 {
                            HStack {
                                Text("历史还欠")
                                Spacer()
                                Text(money(historyOwed)).foregroundStyle(.red).bold()
                            }
                        }
                        ForEach(Array(history.prefix(5))) { old in
                            VStack(alignment: .leading, spacing: 2) {
                                HStack {
                                    Text(old.date, style: .date).font(.subheadline)
                                    Spacer()
                                    Text(money(old.total)).font(.subheadline)
                                }
                                Text(old.items.map { "\($0.part)\($0.name)" }.joined(separator: "、"))
                                    .font(.caption).foregroundStyle(.secondary).lineLimit(1)
                            }
                        }
                    }
                }
            }
            .navigationTitle(repair.plate.isEmpty ? "新建维修单" : repair.plate)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") {
                        // 取消时清掉本次新加的照片文件，不留垃圾
                        for name in repair.photos where !originalPhotos.contains(name) {
                            PhotoStore.deleteFile(named: name)
                        }
                        dismiss()
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") {
                        // 保存时把被移除的旧照片文件一并删掉
                        for name in originalPhotos where !repair.photos.contains(name) {
                            PhotoStore.deleteFile(named: name)
                        }
                        var r = repair
                        r.plate = r.plate.trimmingCharacters(in: .whitespaces)
                        if r.total > 0 && r.owed <= 0 {
                            r.paid = true
                        } else if r.paidAmount > 0 {
                            r.paid = false
                        }
                        onSave(r)
                        dismiss()
                    }
                    .disabled(repair.plate.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .sheet(isPresented: $showCamera) {
                ImagePicker(sourceType: .camera, isPresented: $showCamera) { image in
                    if let image = image, let name = PhotoStore.save(image) {
                        repair.photos.append(name)
                    }
                }
            }
            .sheet(item: $selectedPhoto) { ref in
                PhotoDetailView(name: ref.id)
            }
            .onChange(of: pickerItems) { items in
                guard !items.isEmpty else { return }
                Task {
                    var names: [String] = []
                    for item in items {
                        if let data = try? await item.loadTransferable(type: Data.self),
                           let img = UIImage(data: data),
                           let name = PhotoStore.save(img) {
                            names.append(name)
                        }
                    }
                    await MainActor.run {
                        repair.photos.append(contentsOf: names)
                        pickerItems = []
                    }
                }
            }
        }
    }

    @ViewBuilder
    func thumb(named name: String) -> some View {
        if let img = PhotoStore.image(named: name) {
            Image(uiImage: img)
                .resizable()
                .scaledToFill()
                .frame(width: 76, height: 76)
                .clipped()
                .cornerRadius(8)
        } else {
            ZStack {
                Color.gray.opacity(0.2)
                Image(systemName: "photo").foregroundStyle(.secondary)
            }
            .frame(width: 76, height: 76)
            .cornerRadius(8)
        }
    }
}

// MARK: - 相机封装

struct ImagePicker: UIViewControllerRepresentable {
    var sourceType: UIImagePickerController.SourceType
    @Binding var isPresented: Bool
    var onPick: (UIImage?) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = sourceType
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: UIImagePickerController, context: Context) {}

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let parent: ImagePicker
        init(_ parent: ImagePicker) { self.parent = parent }

        func imagePickerController(_ picker: UIImagePickerController,
                                   didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            let image = info[.originalImage] as? UIImage
            parent.onPick(image)
            parent.isPresented = false
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            parent.onPick(nil)
            parent.isPresented = false
        }
    }
}
