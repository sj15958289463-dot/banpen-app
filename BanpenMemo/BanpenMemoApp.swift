import SwiftUI
import PhotosUI
import UIKit
import UniformTypeIdentifiers
import Vision
import VisionKit
import CoreImage
import Compression

// 修车管家 v1.2（第三版批量升级）
// 新增：界面分色大字体数字日期、扫车牌、扫车架号查配置、客户扫码看单、故障码查询、配件图跳转与照片标注、设置（店名/VIN接口Key）。
// 新增：App 图标、项目联想索引、钣喷+机修+美容预设库、多照片（拍照/相册多选）、
// 欠款记清（定金/已收/欠款/收款方式）、备注+颜色色号、预计交车、
// 数据备份导出/导入（含照片）、导出 CSV、本车历史汇总、列表快捷拨打/推进状态。
// 维修项目自动时间戳（createdAt）：快捷添加/联想点选/手动首次填名时打，编辑不重置，旧项目无戳不编造。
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

/// 项目添加时间显示：同年「12-25 09:32」，跨年带年份「2025-12-25 09:32」
func itemTimeText(_ date: Date) -> String {
    let fmt = DateFormatter()
    fmt.locale = Locale(identifier: "zh_CN")
    let sameYear = Calendar.current.component(.year, from: date)
        == Calendar.current.component(.year, from: Date())
    fmt.dateFormat = sameYear ? "MM-dd HH:mm" : "yyyy-MM-dd HH:mm"
    return fmt.string(from: date)
}

/// 纯数字日期：2026-12-25（不出现英文月份）
func dateText(_ date: Date) -> String {
    let fmt = DateFormatter()
    fmt.locale = Locale(identifier: "zh_CN")
    fmt.dateFormat = "yyyy-MM-dd"
    return fmt.string(from: date)
}

/// 板块标题：约20号粗体，带色点区分
struct SectionTitle: View {
    let title: String
    let color: Color
    init(_ title: String, _ color: Color) { self.title = title; self.color = color }
    var body: some View {
        HStack(spacing: 6) {
            Circle().fill(color).frame(width: 10, height: 10)
            Text(title).font(.system(size: 20, weight: .bold)).foregroundStyle(.primary)
        }
        .textCase(nil)
        .padding(.top, 6)
    }
}

extension View {
    /// 板块淡色底（opacity 色，深色模式下同样可读）
    func sectionTint(_ color: Color) -> some View {
        listRowBackground(color.opacity(0.10))
    }
}

/// 数字日期行：显示 yyyy-MM-dd，点开是中文日历滚轮/月历，无英文
struct NumericDateRow: View {
    let title: String
    @Binding var date: Date
    @State var showPicker = false
    var body: some View {
        Button { showPicker = true } label: {
            HStack {
                Text(title).foregroundStyle(.primary)
                Spacer()
                Text(dateText(date)).foregroundStyle(.blue).monospacedDigit()
                Image(systemName: "calendar").foregroundStyle(.blue)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .sheet(isPresented: $showPicker) {
            NavigationStack {
                VStack {
                    DatePicker(title, selection: $date, displayedComponents: .date)
                        .datePickerStyle(.graphical)
                        .labelsHidden()
                        .environment(\.locale, Locale(identifier: "zh_CN"))
                    Spacer()
                }
                .padding()
                .navigationTitle(title)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("确定") { showPicker = false }
                    }
                }
            }
            .presentationDetents([.medium, .large])
        }
    }
}

// MARK: - 数据模型（向后兼容旧数据）

struct RepairItem: Codable, Identifiable {
    var id = UUID()
    var part: String = ""
    var name: String = ""
    var price: Double = 0
    var createdAt: Date? = nil      // 项目添加时间，旧数据无此字段为 nil（不编造）

    enum CodingKeys: String, CodingKey { case id, part, name, price, createdAt }

    init() {}   // 手动空白行：先不打戳，项目名首次填上时再打（见 ItemRow）
    init(part: String, name: String, price: Double) {
        // 快捷添加 / 搜索点选生成的新项目：添加当下打戳
        self.part = part
        self.name = name
        self.price = price
        self.createdAt = Date()
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        part = try c.decodeIfPresent(String.self, forKey: .part) ?? ""
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? ""
        price = try c.decodeIfPresent(Double.self, forKey: .price) ?? 0
        createdAt = try c.decodeIfPresent(Date.self, forKey: .createdAt)
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(part, forKey: .part)
        try c.encode(name, forKey: .name)
        try c.encode(price, forKey: .price)
        try c.encodeIfPresent(createdAt, forKey: .createdAt)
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
    // 第三版新增字段
    var vin: String = ""            // 车架号
    var faultRecords: [FaultRecord] = []        // 故障码记录（清码前留档）
    var photoAnnotations: [PhotoAnnotation] = [] // 照片点位标注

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
        case vin, faultRecords, photoAnnotations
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
        vin = try c.decodeIfPresent(String.self, forKey: .vin) ?? ""
        faultRecords = try c.decodeIfPresent([FaultRecord].self, forKey: .faultRecords) ?? []
        photoAnnotations = try c.decodeIfPresent([PhotoAnnotation].self, forKey: .photoAnnotations) ?? []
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
        try c.encode(vin, forKey: .vin)
        try c.encode(faultRecords, forKey: .faultRecords)
        try c.encode(photoAnnotations, forKey: .photoAnnotations)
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
    var version: Int = 3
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
        var lines = ["进厂日期,预计交车,车牌,车型,车架号,公里数,颜色色号,客户,电话,维修项目,项目添加时间,故障码,合计,定金,已收,欠款,收款方式,状态,备注"]
        for r in repairs.sorted(by: { $0.date > $1.date }) {
            let itemsText = r.items.map { "\($0.part)\($0.name) \(money($0.price))" }.joined(separator: "；")
            // 与维修项目一一对应；旧项目无时间戳留「—」，不编造
            let itemsTimeText = r.items.map { item -> String in
                let label = "\(item.part)\(item.name)"
                if let createdAt = item.createdAt {
                    return "\(label) \(itemTimeText(createdAt))"
                }
                return "\(label) —"
            }.joined(separator: "；")
            let row = [
                fmt.string(from: r.date),
                r.dueDate.map { fmt.string(from: $0) } ?? "",
                r.plate, r.model, r.vin, r.mileage, r.colorCode, r.customer, r.phone,
                itemsText,
                itemsTimeText,
                r.faultRecords.map { $0.code }.joined(separator: "；"),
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
    @State var showPlateScan = false
    @State var newRepair: Repair?
    @State var scannedPlate: String?
    @State var showFaultTool = false
    @State var showSettings = false
    @AppStorage("shopName") var shopName = "修车管家"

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
                Section {
                    HStack(spacing: 12) {
                        Button { showPlateScan = true } label: {
                            Label("扫车牌开单", systemImage: "barcode.viewfinder")
                                .frame(maxWidth: .infinity).padding(.vertical, 10)
                                .background(Color.orange.opacity(0.15)).cornerRadius(10)
                        }
                        Button { showFaultTool = true } label: {
                            Label("故障码查询", systemImage: "exclamationmark.triangle")
                                .frame(maxWidth: .infinity).padding(.vertical, 10)
                                .background(Color.red.opacity(0.12)).cornerRadius(10)
                        }
                    }
                    .buttonStyle(.plain)
                    .font(.system(size: 17, weight: .semibold))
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
                        Button { showSettings = true } label: {
                            Label("设置（店名 / VIN接口Key）", systemImage: "gearshape")
                        }
                        Button { showFaultTool = true } label: {
                            Label("故障码查询", systemImage: "exclamationmark.triangle")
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
            .sheet(item: $newRepair) { r in
                EditView(repair: r, allRepairs: store.repairs) { store.repairs.append($0) }
            }
            .sheet(isPresented: $showPlateScan) {
                ScanSheet(mode: .plate) { plate in
                    // 等扫码页收起后再弹确认框，避免两个弹窗打架
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
                        scannedPlate = plate
                    }
                }
            }
            .sheet(isPresented: $showFaultTool) {
                FaultCodeView()
            }
            .sheet(isPresented: $showSettings) {
                SettingsView()
            }
            .alert("扫到车牌", isPresented: Binding(
                get: { scannedPlate != nil },
                set: { if !$0 { scannedPlate = nil } }
            )) {
                if let plate = scannedPlate {
                    let same = store.repairs.filter { $0.plate.uppercased() == plate.uppercased() }
                    if let latest = same.sorted(by: { $0.date > $1.date }).first {
                        Button("打开最近一单") { editing = latest; scannedPlate = nil }
                    }
                    Button("新建一单") {
                        var r = Repair(); r.plate = plate
                        if let latest = same.sorted(by: { $0.date > $1.date }).first {
                            r.model = latest.model; r.customer = latest.customer
                            r.phone = latest.phone; r.vin = latest.vin; r.colorCode = latest.colorCode
                        }
                        newRepair = r; scannedPlate = nil
                    }
                }
                Button("取消", role: .cancel) { scannedPlate = nil }
            } message: {
                if let plate = scannedPlate {
                    let same = store.repairs.filter { $0.plate.uppercased() == plate.uppercased() }
                    if same.isEmpty {
                        Text("\(plate)\n这台车以前没来过，新建一单？")
                    } else {
                        let owed = same.reduce(0) { $0 + $1.owed }
                        Text("\(plate)\n以前来过 \(same.count) 次\(owed > 0 ? "，还欠 \(money(owed))" : "，无欠款")")
                    }
                }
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
                    Text("交车 \(dateText(due))")
                        .font(.caption)
                        .foregroundStyle(due < Calendar.current.startOfDay(for: Date()) ? .red : .secondary)
                } else {
                    Text(dateText(r.date)).font(.caption).foregroundStyle(.secondary)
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
    @State var lastNameEmpty: Bool   // 上一次项目名是否为空，用于判断「首次填上」打时间戳

    init(item: Binding<RepairItem>) {
        _item = item
        // 打开已有项目时不立刻弹联想列表，用户改字后才索引
        let initial = item.wrappedValue.name.isEmpty ? item.wrappedValue.part : item.wrappedValue.name
        _dismissedQuery = State(initialValue: initial.trimmingCharacters(in: .whitespaces))
        _lastNameEmpty = State(initialValue: item.wrappedValue.name
            .trimmingCharacters(in: .whitespaces).isEmpty)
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
            // 自动时间戳：项目名首次从空变为非空时打；已有时间戳永不重置，
            // 编辑已有项目（哪怕旧项目没时间戳）也不会补打冒充添加时间
            .onChange(of: item.name) { newName in
                let nowEmpty = newName.trimmingCharacters(in: .whitespaces).isEmpty
                if lastNameEmpty && !nowEmpty && item.createdAt == nil {
                    item.createdAt = Date()
                }
                lastNameEmpty = nowEmpty
            }
            if let createdAt = item.createdAt {
                Text("\(itemTimeText(createdAt)) 添加")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            ForEach(suggestions) { preset in
                Button {
                    // 空白行联想点选 = 新项目，打戳；已有项目改选不重置
                    if lastNameEmpty && item.createdAt == nil {
                        item.createdAt = Date()
                    }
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

// MARK: - 照片大图与点位标注（配件卡扣位置、损伤处等）

struct PhotoAnnotation: Codable, Identifiable {
    var id = UUID()
    var photoName: String = ""
    var x: Double = 0.5    // 相对坐标 0~1（以图片显示区域为准）
    var y: Double = 0.5
    var label: String = ""

    enum CodingKeys: String, CodingKey { case id, photoName, x, y, label }
    init() {}
    init(photoName: String, x: Double, y: Double, label: String) {
        self.photoName = photoName; self.x = x; self.y = y; self.label = label
    }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        photoName = try c.decodeIfPresent(String.self, forKey: .photoName) ?? ""
        x = try c.decodeIfPresent(Double.self, forKey: .x) ?? 0.5
        y = try c.decodeIfPresent(Double.self, forKey: .y) ?? 0.5
        label = try c.decodeIfPresent(String.self, forKey: .label) ?? ""
    }
}

struct PhotoDetailView: View {
    let name: String
    @State var annotations: [PhotoAnnotation]
    var onAnnotationsChange: ([PhotoAnnotation]) -> Void = { _ in }
    @Environment(\.dismiss) var dismiss
    @State var pendingPoint: CGPoint?
    @State var pendingLabel = ""
    @State var showLabelPrompt = false

    init(name: String, annotations: [PhotoAnnotation] = [],
         onAnnotationsChange: @escaping ([PhotoAnnotation]) -> Void = { _ in }) {
        self.name = name
        _annotations = State(initialValue: annotations)
        self.onAnnotationsChange = onAnnotationsChange
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                if let img = PhotoStore.image(named: name) {
                    GeometryReader { geo in
                        let rect = fittedRect(imageSize: img.size, in: geo.size)
                        ZStack(alignment: .topLeading) {
                            Color.black
                            Image(uiImage: img)
                                .resizable()
                                .frame(width: rect.width, height: rect.height)
                                .offset(x: rect.minX, y: rect.minY)
                            ForEach(Array(annotations.enumerated()), id: \.element.id) { idx, ann in
                                marker(index: idx + 1, label: ann.label)
                                    .position(x: rect.minX + ann.x * rect.width,
                                              y: rect.minY + ann.y * rect.height)
                            }
                        }
                        .contentShape(Rectangle())
                        .gesture(
                            DragGesture(minimumDistance: 0)
                                .onEnded { value in
                                    let loc = value.location
                                    guard rect.contains(loc), rect.width > 0, rect.height > 0 else { return }
                                    pendingPoint = CGPoint(
                                        x: (loc.x - rect.minX) / rect.width,
                                        y: (loc.y - rect.minY) / rect.height)
                                    pendingLabel = ""
                                    showLabelPrompt = true
                                }
                        )
                    }
                } else {
                    Text("照片文件不存在").foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(Color.black)
                }
                VStack(alignment: .leading, spacing: 6) {
                    Text("点照片任意位置加点位标注（如：卡扣在这、此处凹陷）。标注随维修单保存，记得回上一页点保存。")
                        .font(.caption).foregroundStyle(.secondary)
                    if annotations.isEmpty {
                        Text("暂无标注").font(.caption).foregroundStyle(.secondary)
                    } else {
                        ScrollView {
                            VStack(alignment: .leading, spacing: 6) {
                                ForEach(Array(annotations.enumerated()), id: \.element.id) { idx, ann in
                                    HStack {
                                        Text("\(idx + 1). \(ann.label)").font(.subheadline)
                                        Spacer()
                                        Button(role: .destructive) {
                                            annotations.removeAll { $0.id == ann.id }
                                            onAnnotationsChange(annotations)
                                        } label: {
                                            Image(systemName: "trash")
                                        }
                                    }
                                }
                            }
                        }
                        .frame(maxHeight: 140)
                    }
                }
                .padding()
            }
            .navigationTitle("照片标注")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭") { dismiss() }
                }
            }
            .alert("添加标注", isPresented: $showLabelPrompt) {
                TextField("标注文字，如：卡扣位置", text: $pendingLabel)
                Button("添加") {
                    if let pt = pendingPoint {
                        let label = pendingLabel.trimmingCharacters(in: .whitespaces)
                        annotations.append(PhotoAnnotation(
                            photoName: name, x: Double(pt.x), y: Double(pt.y),
                            label: label.isEmpty ? "标注" : label))
                        onAnnotationsChange(annotations)
                    }
                    pendingPoint = nil
                }
                Button("取消", role: .cancel) { pendingPoint = nil }
            } message: {
                Text("给这个点位写个说明")
            }
        }
    }

    func fittedRect(imageSize: CGSize, in container: CGSize) -> CGRect {
        guard imageSize.width > 0, imageSize.height > 0,
              container.width > 0, container.height > 0 else { return .zero }
        let scale = min(container.width / imageSize.width, container.height / imageSize.height)
        let w = imageSize.width * scale
        let h = imageSize.height * scale
        return CGRect(x: (container.width - w) / 2, y: (container.height - h) / 2,
                      width: w, height: h)
    }

    func marker(index: Int, label: String) -> some View {
        VStack(spacing: 2) {
            Text("\(index)")
                .font(.caption).bold().foregroundStyle(.white)
                .frame(width: 22, height: 22)
                .background(Color.red).clipShape(Circle())
                .overlay(Circle().stroke(Color.white, lineWidth: 1.5))
            Text(label)
                .font(.caption2).foregroundStyle(.white)
                .padding(.horizontal, 5).padding(.vertical, 2)
                .background(Color.black.opacity(0.65)).cornerRadius(4)
                .lineLimit(1)
        }
        .allowsHitTesting(false)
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
    @State var showPlateScan = false
    @State var showVinScan = false
    @State var showFaultTool = false
    @State var showCustomerShare = false
    @State var vinQuerying = false
    @State var vinResult: VinResult?
    @State var vinMessage: String?
    @AppStorage("shopName") var shopName = "修车管家"
    @AppStorage("vinApiKey") var vinApiKey = ""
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
                Section {
                    HStack {
                        TextField("车牌号", text: $repair.plate)
                            .textInputAutocapitalization(.characters)
                        Button { showPlateScan = true } label: {
                            Label("扫车牌", systemImage: "barcode.viewfinder")
                        }
                        .buttonStyle(.plain).foregroundStyle(.blue)
                    }
                    TextField("车型", text: $repair.model)
                    HStack {
                        TextField("车架号 VIN（17位）", text: $repair.vin)
                            .textInputAutocapitalization(.characters)
                            .autocorrectionDisabled()
                            .font(.system(size: 15, design: .monospaced))
                        Button { showVinScan = true } label: {
                            Label("扫VIN", systemImage: "barcode.viewfinder")
                        }
                        .buttonStyle(.plain).foregroundStyle(.blue)
                    }
                    if let offline = VinDecoder.offlineInfo(repair.vin) {
                        Text(offline).font(.subheadline).foregroundStyle(.secondary)
                    }
                    if VinDecoder.isValid(repair.vin) {
                        Button {
                            queryVin()
                        } label: {
                            if vinQuerying {
                                HStack { ProgressView(); Text("正在查配置…") }
                            } else {
                                Label(vinApiKey.isEmpty ? "查精确配置（可选接口，未启用）" : "联网查车型配置",
                                      systemImage: "magnifyingglass")
                            }
                        }
                        .disabled(vinQuerying)
                    }
                    if let vinMessage = vinMessage {
                        Text(vinMessage).font(.caption).foregroundStyle(.orange)
                    }
                    if let result = vinResult {
                        VStack(alignment: .leading, spacing: 4) {
                            if !result.displayName.isEmpty {
                                Text(result.displayName).font(.headline)
                            }
                            if !result.detailLine.isEmpty {
                                Text(result.detailLine).font(.subheadline).foregroundStyle(.secondary)
                            }
                            if !result.displayName.isEmpty {
                                Button("填入车型：\(result.displayName)") {
                                    repair.model = result.displayName
                                }
                            }
                            ForEach(result.candidates, id: \.self) { cand in
                                Button("候选：\(cand)") { repair.model = cand }
                                    .font(.subheadline)
                            }
                        }
                    }
                    TextField("公里数", text: $repair.mileage).keyboardType(.numberPad)
                    TextField("颜色 / 色号（补漆对色用）", text: $repair.colorCode)
                    NumericDateRow(title: "进厂日期", date: $repair.date)
                    Toggle("设置预计交车日期", isOn: Binding(
                        get: { repair.dueDate != nil },
                        set: { on in
                            repair.dueDate = on
                                ? (repair.dueDate ?? Calendar.current.date(byAdding: .day, value: 3, to: repair.date) ?? repair.date)
                                : nil
                        }
                    ))
                    if repair.dueDate != nil {
                        NumericDateRow(title: "预计交车", date: Binding(
                            get: { repair.dueDate ?? repair.date },
                            set: { repair.dueDate = $0 }
                        ))
                    }
                } header: {
                    SectionTitle("车辆信息", .blue)
                }
                .sectionTint(.blue)

                Section {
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
                } header: {
                    SectionTitle("客户", .green)
                }
                .sectionTint(.green)

                Section {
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
                } header: {
                    SectionTitle("维修项目（打一个字就有联想）", .orange)
                }
                .sectionTint(.orange)

                Section {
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
                } header: {
                    SectionTitle("快捷添加（钣喷 / 机修 / 美容）", .orange)
                }
                .sectionTint(.orange)

                Section {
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
                    Text("点照片看大图，可在照片上加点位标注（如卡扣位置、损伤处）；改完记得点右上角保存。")
                        .font(.caption).foregroundStyle(.secondary)
                } header: {
                    SectionTitle("照片（可多存，可标注）", .gray)
                }
                .sectionTint(.gray)

                Section {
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
                } header: {
                    SectionTitle("收款", .purple)
                }
                .sectionTint(.purple)

                Section {
                    if repair.faultRecords.isEmpty {
                        Text("还没记录故障码。清码前先记下来，免得清完忘了报的什么。")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    ForEach(repair.faultRecords) { rec in
                        VStack(alignment: .leading, spacing: 2) {
                            HStack {
                                Text(rec.code).font(.system(size: 18, weight: .bold, design: .monospaced))
                                Text(rec.title).font(.subheadline)
                                Spacer()
                                Text(itemTimeText(rec.date)).font(.caption).foregroundStyle(.secondary)
                            }
                            if !rec.note.isEmpty {
                                Text(rec.note).font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                    .onDelete { repair.faultRecords.remove(atOffsets: $0) }
                    Button { showFaultTool = true } label: {
                        Label("查故障码 / 拍诊断报告提取", systemImage: "exclamationmark.triangle")
                    }
                } header: {
                    SectionTitle("故障码记录", .red)
                }
                .sectionTint(.red)

                Section {
                    Button { showCustomerShare = true } label: {
                        Label("生成客户扫码二维码（不含价格）", systemImage: "qrcode")
                    }
                    Text("客户微信扫码看维修项目和进度；价格、欠款、电话不进二维码。")
                        .font(.caption).foregroundStyle(.secondary)
                    Button {
                        PartsLookup.open(repair: repair)
                    } label: {
                        Label("查配件分解图（跳外部查询，已复制车架号）", systemImage: "wrench.and.screwdriver")
                    }
                    Button {
                        PartsLookup.searchWeb(repair: repair)
                    } label: {
                        Label("网上搜这款车配件图", systemImage: "magnifyingglass")
                    }
                    Text("原厂分解图是付费数据库，跳转后部分站点需登录/付费；自己拍的拆装照片在上面照片区标注存档，下次同款车直接翻。")
                        .font(.caption).foregroundStyle(.secondary)
                } header: {
                    SectionTitle("客户分享与配件图", .teal)
                }
                .sectionTint(.teal)

                Section {
                    Picker("状态", selection: $repair.status) {
                        ForEach(statuses, id: \.self) { Text($0) }
                    }
                    TextField("备注（客户要求、注意事项等）", text: $repair.note, axis: .vertical)
                        .lineLimit(3...6)
                } header: {
                    SectionTitle("状态与备注", .gray)
                }
                .sectionTint(.gray)

                if !history.isEmpty {
                    Section {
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
                                    Text(dateText(old.date)).font(.subheadline)
                                    Spacer()
                                    Text(money(old.total)).font(.subheadline)
                                }
                                Text(old.items.map { "\($0.part)\($0.name)" }.joined(separator: "、"))
                                    .font(.caption).foregroundStyle(.secondary).lineLimit(1)
                            }
                        }
                    } header: {
                        SectionTitle("本车历史（同车牌）", .blue)
                    }
                    .sectionTint(.blue)
                }
            }
            .font(.system(size: 18))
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
                        r.vin = VinDecoder.normalize(r.vin)
                        r.photoAnnotations = r.photoAnnotations.filter { r.photos.contains($0.photoName) }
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
                PhotoDetailView(
                    name: ref.id,
                    annotations: repair.photoAnnotations.filter { $0.photoName == ref.id }
                ) { updated in
                    repair.photoAnnotations.removeAll { $0.photoName == ref.id }
                    repair.photoAnnotations.append(contentsOf: updated)
                }
            }
            .sheet(isPresented: $showPlateScan) {
                ScanSheet(mode: .plate) { plate in
                    repair.plate = plate
                }
            }
            .sheet(isPresented: $showVinScan) {
                ScanSheet(mode: .vin) { vin in
                    repair.vin = vin
                    vinResult = nil
                    vinMessage = nil
                }
            }
            .sheet(isPresented: $showFaultTool) {
                FaultCodeView(
                    onAddRecord: { rec in
                        if !repair.faultRecords.contains(where: { $0.code == rec.code }) {
                            repair.faultRecords.append(rec)
                        }
                    },
                    onAddItem: { part, name in
                        repair.items.append(RepairItem(part: part, name: name, price: 0))
                    }
                )
            }
            .sheet(isPresented: $showCustomerShare) {
                CustomerShareView(repair: repair, shopName: shopName.isEmpty ? "修车管家" : shopName)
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

    func queryVin() {
        let vin = VinDecoder.normalize(repair.vin)
        repair.vin = vin
        guard VinDecoder.isValid(vin) else {
            vinMessage = "车架号不是17位或含 I/O/Q，先核对再查，免得白扣次数"
            return
        }
        if let cached = VinCache.load(vin) {
            vinResult = cached
            vinMessage = "这是上次查过的结果（本地缓存，不扣次数）"
            return
        }
        let key = vinApiKey.trimmingCharacters(in: .whitespaces)
        guard !key.isEmpty else {
            vinMessage = "精确配置接口还没启用（可选功能）。上面离线解码的厂家和年款照常能用；以后想查具体款型，再到设置里填接口 Key。"
            return
        }
        vinQuerying = true
        vinMessage = nil
        Task {
            let outcome = await VinAPI.query(vin: vin, apiKey: key)
            await MainActor.run {
                vinQuerying = false
                switch outcome {
                case .success(let result):
                    vinResult = result
                    VinCache.save(vin, result)
                    if result.displayName.isEmpty && result.candidates.isEmpty {
                        vinMessage = "接口没查到这台车（可能太冷门或车架号有误），已保留离线结果"
                    }
                case .failure(let message):
                    vinMessage = message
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

// MARK: - 设置（店名 / VIN 接口 Key，Key 只存本机，绝不写进代码）

struct SettingsView: View {
    @Environment(\.dismiss) var dismiss
    @AppStorage("shopName") var shopName = "修车管家"
    @AppStorage("vinApiKey") var vinApiKey = ""

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("店名（客户扫码页面顶部显示）", text: $shopName)
                } header: {
                    SectionTitle("店铺", .orange)
                } footer: {
                    Text("不填就显示「修车管家」。")
                }
                .sectionTint(.orange)

                Section {
                    TextField("站长工具 VIN 接口 APIKey（可选）", text: $vinApiKey)
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.never)
                        .font(.system(size: 14, design: .monospaced))
                    if !vinApiKey.isEmpty {
                        Button("清除 Key", role: .destructive) { vinApiKey = "" }
                    }
                } header: {
                    SectionTitle("VIN 查配置接口（可选）", .blue)
                } footer: {
                    Text("不填也能用：扫车架号会离线显示厂家和年款。以后想查精确配置（具体款型/发动机/变速箱），再去站长工具开放平台注册买套餐（约2毛一次），把 APIKey 粘到这里即可。Key 只存在这台手机里，不会上传。")
                }
                .sectionTint(.blue)
            }
            .navigationTitle("设置")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { dismiss() }
                }
            }
        }
    }
}

// MARK: - 文字识别（拍照 OCR 降级方案 / 诊断报告提取）

enum OCR {
    static func recognize(_ image: UIImage, completion: @escaping ([String]) -> Void) {
        guard let cg = image.cgImage else { completion([]); return }
        let request = VNRecognizeTextRequest { req, _ in
            let lines = (req.results as? [VNRecognizedTextObservation] ?? [])
                .compactMap { $0.topCandidates(1).first?.string }
            DispatchQueue.main.async { completion(lines) }
        }
        request.recognitionLevel = .accurate
        request.recognitionLanguages = ["zh-Hans", "en-US"]
        request.usesLanguageCorrection = false
        let handler = VNImageRequestHandler(cgImage: cg, options: [:])
        DispatchQueue.global(qos: .userInitiated).async {
            try? handler.perform([request])
        }
    }
}

// MARK: - 车牌 / 车架号提取与校验

enum PlateExtractor {
    static let provinces = "京津沪渝冀豫云辽黑湘皖鲁新苏浙赣鄂桂甘晋蒙陕吉闽贵粤青藏川宁琼"

    static func normalize(_ text: String) -> String {
        text.uppercased().filter { !$0.isWhitespace && $0 != "·" && $0 != "." && $0 != "-" && $0 != "•" }
    }

    /// 从一段识别文字里找中国车牌：省份简称+字母+5位（新能源6位），尾字可为警/学/挂/领/使/港/澳
    static func extract(from text: String) -> String? {
        let t = normalize(text)
        let pattern = "[\(provinces)][A-Z][A-Z0-9]{4}[A-Z0-9警学挂领使港澳][A-Z0-9]?"
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return nil }
        let ns = t as NSString
        let matches = regex.matches(in: t, range: NSRange(location: 0, length: ns.length))
        // 优先 8 位新能源牌，其次 7 位
        let candidates = matches.map { ns.substring(with: $0.range) }
        return candidates.first(where: { $0.count == 8 }) ?? candidates.first
    }

    static func isValid(_ plate: String) -> Bool {
        extract(from: plate) == normalize(plate)
    }
}

enum VinDecoder {
    static func normalize(_ text: String) -> String {
        text.uppercased().filter { $0.isLetter || $0.isNumber }
    }

    /// 17位、不含 I/O/Q
    static func isValid(_ vin: String) -> Bool {
        let v = normalize(vin)
        guard v.count == 17 else { return false }
        return !v.contains("I") && !v.contains("O") && !v.contains("Q")
    }

    /// 从识别文字里找 17 位 VIN；含 O/I/Q 的做纠错候选（O→0、I→1、Q→0），调用方必须让用户确认
    static func extract(from text: String) -> (vin: String, corrected: Bool)? {
        let t = normalize(text)
        guard t.count >= 17 else { return nil }
        let chars = Array(t)
        for start in 0...(chars.count - 17) {
            let window = String(chars[start..<(start + 17)])
            if isValid(window) { return (window, false) }
        }
        for start in 0...(chars.count - 17) {
            let window = String(chars[start..<(start + 17)])
            let fixed = window
                .replacingOccurrences(of: "O", with: "0")
                .replacingOccurrences(of: "I", with: "1")
                .replacingOccurrences(of: "Q", with: "0")
            if fixed != window && isValid(fixed) { return (fixed, true) }
        }
        return nil
    }

    /// 第10位年款代码（30年一循环，取离现在最近的合理年份）
    static func modelYear(_ vin: String) -> Int? {
        let v = normalize(vin)
        guard v.count == 17 else { return nil }
        let code = Array(v)[9]
        let letterYears: [Character: Int] = [
            "A": 2010, "B": 2011, "C": 2012, "D": 2013, "E": 2014, "F": 2015,
            "G": 2016, "H": 2017, "J": 2018, "K": 2019, "L": 2020, "M": 2021,
            "N": 2022, "P": 2023, "R": 2024, "S": 2025, "T": 2026, "V": 2027,
            "W": 2028, "X": 2029, "Y": 2030
        ]
        if let y = letterYears[code] { return y }
        if let digit = code.wholeNumberValue, (1...9).contains(digit) {
            return 2000 + digit   // 2001~2009（2031~2039 还没到）
        }
        return nil
    }

    /// 常见厂家 WMI（前3位）离线表，只写有把握的
    static let wmiTable: [String: String] = [
        "LFV": "一汽-大众", "LSV": "上汽大众", "LSG": "上汽通用别克", "LSJ": "上汽名爵",
        "LDC": "东风", "LGB": "东风日产", "LJD": "东风悦达起亚",
        "LVS": "长安福特", "LVR": "长安马自达", "LS5": "长安汽车", "LS4": "长安汽车",
        "LFP": "一汽", "LGC": "一汽丰田", "LFM": "一汽丰田",
        "LVG": "广汽丰田", "LHG": "广汽本田", "LUC": "广汽传祺", "LMG": "广汽三菱",
        "LDP": "东风标致", "LNB": "北京现代", "LBV": "华晨宝马",
        "LE4": "北京奔驰", "WBA": "宝马（进口）", "WBS": "宝马M（进口）",
        "WDB": "奔驰（进口）", "WDD": "奔驰（进口）", "WAU": "奥迪（进口）",
        "WVW": "大众（进口）", "WP0": "保时捷",
        "JTD": "丰田（进口）", "JTM": "丰田（进口）", "JHM": "本田（进口）",
        "JN1": "日产（进口）", "JM1": "马自达（进口）", "KMH": "现代（进口）",
        "KNA": "起亚（进口）", "LGX": "比亚迪", "LC0": "比亚迪", "L6T": "吉利",
        "LB3": "吉利", "LHB": "长城/哈弗", "LGW": "长城", "LZW": "上汽通用五菱",
        "LZZ": "重汽", "LVV": "奇瑞",
        "LSA": "上汽荣威", "LTV": "一汽丰田",
        "LJN": "东风风神", "5YJ": "特斯拉（进口）", "LRW": "特斯拉上海", "XP7": "特斯拉上海",
        "LNP": "上汽通用", "W1K": "奔驰（进口）", "W1N": "奔驰（进口）", "WMW": "MINI",
        "SAL": "路虎", "SAJ": "捷豹", "VF1": "雷诺", "VF3": "标致",
        "ZFA": "菲亚特", "1HG": "本田（美产）", "2HG": "本田（加产）",
        "1FA": "福特（美产）", "1G1": "雪佛兰（美产）", "1GC": "通用（美产）"
    ]

    static func maker(_ vin: String) -> String? {
        let v = normalize(vin)
        guard v.count >= 3 else { return nil }
        return wmiTable[String(v.prefix(3))]
    }

    /// 离线解码一句话，如「一汽-大众 · 2019款（离线解码，精确配置需联网接口）」
    static func offlineInfo(_ vin: String) -> String? {
        let v = normalize(vin)
        guard v.count == 17 else { return nil }
        var parts: [String] = []
        if let maker = maker(v) { parts.append(maker) }
        if let year = modelYear(v) { parts.append("\(year)款") }
        if parts.isEmpty {
            return isValid(v) ? "车架号格式正确（厂家不在离线表里）" : "车架号含 I/O/Q 或位数不对，请核对"
        }
        return parts.joined(separator: " · ") + "（离线解码）"
    }
}

// MARK: - VIN 付费接口（可选启用；Key 只存本机设置，代码里没有任何 Key）

struct VinResult: Codable {
    var brand: String = ""
    var series: String = ""
    var modelName: String = ""
    var engine: String = ""
    var gearbox: String = ""
    var candidates: [String] = []

    var displayName: String {
        let name = modelName.trimmingCharacters(in: .whitespaces)
        if !name.isEmpty {
            if !brand.isEmpty && !name.contains(brand) { return "\(brand) \(name)" }
            return name
        }
        return [brand, series].filter { !$0.isEmpty }.joined(separator: " ")
    }
    var detailLine: String {
        var parts: [String] = []
        if !engine.isEmpty { parts.append("发动机 \(engine)") }
        if !gearbox.isEmpty { parts.append("变速箱 \(gearbox)") }
        return parts.joined(separator: " · ")
    }
}

enum VinCache {
    static func load(_ vin: String) -> VinResult? {
        guard let dict = UserDefaults.standard.dictionary(forKey: "vinCache") as? [String: Data],
              let data = dict[vin] else { return nil }
        return try? JSONDecoder().decode(VinResult.self, from: data)
    }
    static func save(_ vin: String, _ result: VinResult) {
        var dict = UserDefaults.standard.dictionary(forKey: "vinCache") as? [String: Data] ?? [:]
        if let data = try? JSONEncoder().encode(result) {
            dict[vin] = data
            UserDefaults.standard.set(dict, forKey: "vinCache")
        }
    }
}

enum VinAPI {
    enum Outcome {
        case success(VinResult)
        case failure(String)
    }

    /// 站长工具开放平台 VIN 查询（公开文档：GET，参数 vin / APIKey / ChinazVer=1.0）
    static func query(vin: String, apiKey: String) async -> Outcome {
        var comps = URLComponents(string: "https://openapi.chinaz.net/v1/1014/vin")
        comps?.queryItems = [
            URLQueryItem(name: "vin", value: vin),
            URLQueryItem(name: "APIKey", value: apiKey),
            URLQueryItem(name: "ChinazVer", value: "1.0")
        ]
        guard let url = comps?.url else { return .failure("接口地址拼装失败") }
        do {
            let (data, response) = try await URLSession.shared.data(from: url)
            if let http = response as? HTTPURLResponse, http.statusCode != 200 {
                return .failure("接口返回错误（HTTP \(http.statusCode)），检查 Key 和套餐次数")
            }
            guard let obj = try? JSONSerialization.jsonObject(with: data) else {
                return .failure("接口返回内容看不懂，可能 Key 不对或次数用完")
            }
            return .success(parse(obj))
        } catch {
            return .failure("联网失败：\(error.localizedDescription)。检查网络后重试，这次一般不扣次数。")
        }
    }

    /// 容错解析：递归收集字段，按常见键名映射；候选车型列表单独收集
    static func parse(_ obj: Any) -> VinResult {
        var fields: [String: String] = [:]
        var candidates: [String] = []

        func collect(_ value: Any, key: String?) {
            if let dict = value as? [String: Any] {
                for (k, v) in dict { collect(v, key: k.lowercased()) }
            } else if let arr = value as? [Any] {
                for item in arr {
                    if let dict = item as? [String: Any] {
                        let name = ["name", "typename", "modelname", "model", "carname"]
                            .compactMap { dict[$0] as? String }.first
                        if let name = name, !name.isEmpty, key == "carlist" || key == "list" || key == "data" {
                            candidates.append(name)
                        }
                        collect(dict, key: key)
                    } else if let str = item as? String, key == "carlist" {
                        candidates.append(str)
                    }
                }
            } else if let key = key {
                let str: String?
                if let s = value as? String { str = s }
                else if let n = value as? NSNumber { str = n.stringValue }
                else { str = nil }
                if let str = str, !str.isEmpty, fields[key] == nil {
                    fields[key] = str
                }
            }
        }
        collect(obj, key: nil)

        var result = VinResult()
        result.brand = fields["brand"] ?? fields["brandname"] ?? ""
        result.series = fields["typename"] ?? fields["series"] ?? fields["seriesname"] ?? ""
        result.modelName = fields["name"] ?? fields["modelname"] ?? fields["carname"] ?? ""
        result.engine = fields["enginemodel"] ?? fields["engine"] ?? fields["displacement"] ?? ""
        result.gearbox = fields["gearbox"] ?? fields["transmission"] ?? ""
        // 候选去重、去掉与主结果相同的
        var seen = Set<String>()
        result.candidates = candidates.filter {
            $0 != result.modelName && seen.insert($0).inserted
        }
        return result
    }
}

// MARK: - 配件图跳转（原厂 EPC 是付费数据库，这里跳转外部查询并复制车架号）

enum PartsLookup {
    /// 打开 17vin 配件查询站（公开站点），先把 VIN 复制到剪贴板方便粘贴
    static func open(repair: Repair) {
        if !repair.vin.isEmpty {
            UIPasteboard.general.string = repair.vin
        }
        if let url = URL(string: "https://www.17vin.com/") {
            UIApplication.shared.open(url)
        }
    }

    /// 百度搜「车型 配件分解图」
    static func searchWeb(repair: Repair) {
        let keyword = [repair.model, "配件分解图"].filter { !$0.isEmpty }.joined(separator: " ")
        let query = keyword.isEmpty ? "汽车配件分解图" : keyword
        if !repair.vin.isEmpty {
            UIPasteboard.general.string = repair.vin
        }
        var comps = URLComponents(string: "https://www.baidu.com/s")
        comps?.queryItems = [URLQueryItem(name: "wd", value: query)]
        if let url = comps?.url {
            UIApplication.shared.open(url)
        }
    }
}

// MARK: - 实时扫描（VisionKit DataScanner，iOS16；不可用时拍照 OCR 降级）

enum ScanMode {
    case plate
    case vin
    var title: String { self == .plate ? "扫车牌" : "扫车架号" }
    var hint: String {
        self == .plate ? "把车牌对准框内，识别到会自动弹出确认"
                       : "对准前挡风玻璃下角或铭牌上的17位车架号"
    }
}

struct ScanSheet: View {
    let mode: ScanMode
    var onConfirm: (String) -> Void
    @Environment(\.dismiss) var dismiss
    @State var candidate: String?
    @State var candidateNote = ""
    @State var edited = ""
    @State var showPhotoCamera = false
    @State var scanningPaused = false
    @State var ocrBusy = false

    var scannerAvailable: Bool {
        DataScannerViewController.isSupported && DataScannerViewController.isAvailable
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 12) {
                if let candidate = candidate {
                    // 识别确认：可改，确认了才填入
                    VStack(spacing: 16) {
                        Text(mode == .plate ? "识别到的车牌" : "识别到的车架号")
                            .font(.headline)
                        TextField("核对一下，不对直接改", text: $edited)
                            .font(.system(size: 28, weight: .bold, design: .monospaced))
                            .multilineTextAlignment(.center)
                            .textInputAutocapitalization(.characters)
                            .autocorrectionDisabled()
                            .padding()
                            .background(Color.orange.opacity(0.12))
                            .cornerRadius(12)
                        if !candidateNote.isEmpty {
                            Text(candidateNote).font(.caption).foregroundStyle(.orange)
                                .multilineTextAlignment(.center)
                        }
                        if mode == .vin, let info = VinDecoder.offlineInfo(edited) {
                            Text(info).foregroundStyle(.secondary)
                        }
                        HStack(spacing: 16) {
                            Button("重扫") {
                                self.candidate = nil
                                scanningPaused = false
                            }
                            .buttonStyle(.bordered)
                            Button("就用这个") {
                                onConfirm(mode == .plate
                                          ? PlateExtractor.normalize(edited)
                                          : VinDecoder.normalize(edited))
                                dismiss()
                            }
                            .buttonStyle(.borderedProminent)
                            .disabled(edited.trimmingCharacters(in: .whitespaces).isEmpty)
                        }
                        Spacer()
                    }
                    .padding()
                } else if scannerAvailable {
                    DataScannerView(paused: scanningPaused) { texts in
                        handle(texts: texts)
                    }
                    .cornerRadius(16)
                    .padding(.horizontal)
                    Text(mode.hint).font(.subheadline).foregroundStyle(.secondary)
                    Button("识别不出来？拍照识别") { showPhotoCamera = true }
                        .font(.subheadline)
                } else {
                    VStack(spacing: 16) {
                        Image(systemName: "camera.viewfinder")
                            .font(.system(size: 48)).foregroundStyle(.secondary)
                        Text("这台手机不支持实时扫描，拍照识别一样用")
                            .foregroundStyle(.secondary)
                        Button {
                            showPhotoCamera = true
                        } label: {
                            Label(ocrBusy ? "识别中…" : "拍照识别", systemImage: "camera.fill")
                                .padding(.horizontal, 24).padding(.vertical, 12)
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(ocrBusy)
                        Spacer()
                    }
                    .padding(.top, 40)
                }
            }
            .navigationTitle(mode.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
            }
            .sheet(isPresented: $showPhotoCamera) {
                ImagePicker(sourceType: .camera, isPresented: $showPhotoCamera) { image in
                    guard let image = image else { return }
                    ocrBusy = true
                    OCR.recognize(image) { lines in
                        ocrBusy = false
                        handle(texts: lines)
                        if candidate == nil {
                            candidateNote = "没识别出来，换个角度拍清楚点，或手动输入"
                            edited = ""
                            candidate = ""
                        }
                    }
                }
            }
        }
    }

    func handle(texts: [String]) {
        guard candidate == nil else { return }
        for text in texts {
            if mode == .plate {
                if let plate = PlateExtractor.extract(from: text) {
                    candidate = plate
                    edited = plate
                    candidateNote = "核对一位数都别错：8和B、0和D最容易认混"
                    scanningPaused = true
                    return
                }
            } else {
                if let hit = VinDecoder.extract(from: text) {
                    candidate = hit.vin
                    edited = hit.vin
                    candidateNote = hit.corrected
                        ? "识别里有 O/I/Q，已按 0/1/0 纠正，务必逐位核对再确认"
                        : "逐位核对一遍再确认，错一位查的配置就不是这台车"
                    scanningPaused = true
                    return
                }
            }
        }
    }
}

struct DataScannerView: UIViewControllerRepresentable {
    var paused: Bool
    var onTexts: ([String]) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(onTexts: onTexts) }

    func makeUIViewController(context: Context) -> DataScannerViewController {
        let vc = DataScannerViewController(
            recognizedDataTypes: [.text()],
            qualityLevel: .balanced,
            recognizesMultipleItems: true,
            isHighFrameRateTrackingEnabled: false,
            isHighlightingEnabled: true)
        vc.delegate = context.coordinator
        DispatchQueue.main.async {
            try? vc.startScanning()
        }
        return vc
    }

    func updateUIViewController(_ vc: DataScannerViewController, context: Context) {
        context.coordinator.onTexts = onTexts
        if paused {
            vc.stopScanning()
        } else if !vc.isScanning {
            try? vc.startScanning()
        }
    }

    final class Coordinator: NSObject, DataScannerViewControllerDelegate {
        var onTexts: ([String]) -> Void
        init(onTexts: @escaping ([String]) -> Void) { self.onTexts = onTexts }

        func dataScanner(_ dataScanner: DataScannerViewController,
                         didAdd addedItems: [RecognizedItem],
                         allItems: [RecognizedItem]) {
            emit(allItems)
        }
        func dataScanner(_ dataScanner: DataScannerViewController,
                         didUpdate updatedItems: [RecognizedItem],
                         allItems: [RecognizedItem]) {
            emit(allItems)
        }
        func emit(_ items: [RecognizedItem]) {
            let texts = items.compactMap { item -> String? in
                if case .text(let text) = item { return text.transcript }
                return nil
            }
            if !texts.isEmpty {
                DispatchQueue.main.async { self.onTexts(texts) }
            }
        }
    }
}

// MARK: - 客户扫码看单（二维码只含项目与进度，绝不含价格/欠款/电话）

enum CustomerPayload {
    static let baseURL = "https://sj15958289463-dot.github.io/banpen-app/view.html"

    /// 组装客户版链接。字段白名单：店名/车牌/车型/状态/进厂/预计交车/项目(部位+名+时间)/备注(可选)
    static func makeURL(repair: Repair, shopName: String, includeNote: Bool) -> String {
        var obj: [String: Any] = [
            "s": shopName,
            "p": repair.plate,
            "m": repair.model,
            "st": repair.status,
            "d": dateText(repair.date),
            "items": repair.items
                .filter { !$0.name.trimmingCharacters(in: .whitespaces).isEmpty }
                .map { item -> [String] in
                    [item.part, item.name, item.createdAt.map { itemTimeText($0) } ?? ""]
                }
        ]
        if let due = repair.dueDate { obj["due"] = dateText(due) }
        if includeNote && !repair.note.trimmingCharacters(in: .whitespaces).isEmpty {
            obj["note"] = repair.note
        }
        guard let json = try? JSONSerialization.data(withJSONObject: obj) else {
            return baseURL
        }
        // zlib 压缩：NSData 的 .zlib 是裸 deflate，补上 zlib 头(0x78 0x9C)+Adler32 尾，
        // 这样网页端 DecompressionStream('deflate') 能直接解
        if let raw = try? (json as NSData).compressed(using: .zlib) as Data {
            var wrapped = Data([0x78, 0x9C])
            wrapped.append(raw)
            var adler = adler32(json).bigEndian
            withUnsafeBytes(of: &adler) { wrapped.append(contentsOf: $0) }
            return baseURL + "#d=z" + base64URL(wrapped)
        }
        return baseURL + "#d=p" + base64URL(json)
    }

    static func base64URL(_ data: Data) -> String {
        data.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    static func adler32(_ data: Data) -> UInt32 {
        var a: UInt32 = 1
        var b: UInt32 = 0
        for byte in data {
            a = (a + UInt32(byte)) % 65521
            b = (b + a) % 65521
        }
        return (b << 16) | a
    }

    static func qrImage(for text: String) -> UIImage? {
        guard let filter = CIFilter(name: "CIQRCodeGenerator") else { return nil }
        filter.setValue(Data(text.utf8), forKey: "inputMessage")
        filter.setValue("M", forKey: "inputCorrectionLevel")
        guard let output = filter.outputImage else { return nil }
        let scaled = output.transformed(by: CGAffineTransform(scaleX: 12, y: 12))
        let context = CIContext()
        guard let cg = context.createCGImage(scaled, from: scaled.extent) else { return nil }
        return UIImage(cgImage: cg)
    }
}

struct CustomerShareView: View {
    let repair: Repair
    let shopName: String
    @Environment(\.dismiss) var dismiss
    @State var includeNote = false
    @State var copied = false

    var url: String {
        CustomerPayload.makeURL(repair: repair, shopName: shopName, includeNote: includeNote)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    Text("客户用微信扫这个码，就能看到维修项目和进度")
                        .font(.subheadline).foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                    if let qr = CustomerPayload.qrImage(for: url) {
                        Image(uiImage: qr)
                            .interpolation(.none)
                            .resizable()
                            .scaledToFit()
                            .frame(width: 260, height: 260)
                            .padding(12)
                            .background(Color.white)
                            .cornerRadius(16)
                            .shadow(radius: 4)
                    }
                    Text("\(repair.plate) · \(repair.model) · \(repair.status)")
                        .font(.headline)
                    Toggle("带上备注（备注里如果写了价格就别开）", isOn: $includeNote)
                        .font(.subheadline)
                    if url.count > 1800 {
                        Text("项目比较多，二维码比较密，扫不出来就用下面「分享链接」发微信")
                            .font(.caption).foregroundStyle(.orange)
                            .multilineTextAlignment(.center)
                    }
                    HStack(spacing: 12) {
                        if let link = URL(string: url) {
                            ShareLink(item: link) {
                                Label("分享链接", systemImage: "link")
                            }
                            .buttonStyle(.borderedProminent)
                        }
                        if let file = qrFile() {
                            ShareLink(item: file) {
                                Label("分享二维码图", systemImage: "qrcode")
                            }
                            .buttonStyle(.bordered)
                        }
                        Button {
                            UIPasteboard.general.string = url
                            copied = true
                        } label: {
                            Label(copied ? "已复制" : "复制链接", systemImage: "doc.on.doc")
                        }
                        .buttonStyle(.bordered)
                    }
                    Text("链接里只有店名、车牌、车型、状态、日期和维修项目，没有价格、欠款和电话。链接谁拿到谁能看，别发到无关的群里。项目有变动时重新生成一个码发客户。")
                        .font(.caption).foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
                .padding()
            }
            .navigationTitle("客户扫码看单")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭") { dismiss() }
                }
            }
        }
    }

    func qrFile() -> URL? {
        guard let qr = CustomerPayload.qrImage(for: url),
              let data = qr.pngData() else { return nil }
        let fileURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("客户扫码-\(repair.plate).png")
        do {
            try data.write(to: fileURL)
            return fileURL
        } catch {
            return nil
        }
    }
}

// MARK: - 故障码查询（内置通用 OBD 码库，离线免费；厂家专用码查不到会明说）

struct FaultRecord: Codable, Identifiable {
    var id = UUID()
    var code: String = ""
    var title: String = ""
    var date: Date = Date()
    var note: String = ""

    enum CodingKeys: String, CodingKey { case id, code, title, date, note }
    init() {}
    init(code: String, title: String, note: String = "") {
        self.code = code; self.title = title; self.note = note
    }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        code = try c.decodeIfPresent(String.self, forKey: .code) ?? ""
        title = try c.decodeIfPresent(String.self, forKey: .title) ?? ""
        date = try c.decodeIfPresent(Date.self, forKey: .date) ?? Date()
        note = try c.decodeIfPresent(String.self, forKey: .note) ?? ""
    }
}

struct FaultInfo: Identifiable {
    let code: String
    let title: String
    let category: String
    var id: String { code }
    init(_ code: String, _ title: String, _ category: String) {
        self.code = code; self.title = title; self.category = category
    }
    var causes: String { FaultCatalog.templates[category]?.0 ?? "传感器/执行器本身、线路插头、供电接地或控制模块问题" }
    var checks: String { FaultCatalog.templates[category]?.1 ?? "先看插头松动进水氧化→量供电和接地→量信号→清码路试看是否复现→再怀疑部件本身" }
    var parts: String { FaultCatalog.templates[category]?.2 ?? "相关传感器/执行器" }
}

enum FaultCatalog {
    /// 分类模板：(可能原因按概率, 检查顺序, 相关部件)
    static let templates: [String: (String, String, String)] = [
        "失火": ("火花塞老化、点火线圈弱、喷油嘴堵、进气漏气、气缸压力低（气门/活塞环）",
                 "先对调点火线圈看失火缸跟不跟走→查火花塞→查喷油嘴和燃油压力→测气缸压力",
                 "火花塞/点火线圈/喷油嘴"),
        "混合气稀": ("进气系统漏气（真空管、进气歧管垫）、空气流量计脏/失准、燃油压力低、氧传感器老化、排气歧管漏气",
                   "烟雾测漏或喷化油器清洗剂听转速变化→看长期燃油修正数据流→量燃油压力→查空气流量计",
                   "进气管路/空气流量计/燃油泵/氧传感器"),
        "混合气浓": ("喷油嘴滴漏、燃油压力过高、空气流量计失准、冷却液温度传感器报低、活性炭罐电磁阀常开",
                   "看燃油修正数据流→量燃油压力→查喷油嘴滴漏→核对水温传感器读数与实际",
                   "喷油嘴/燃油压力调节/空气流量计/水温传感器"),
        "混合气": ("进气漏气、燃油压力异常、空气流量计或氧传感器失准",
                  "看长短期燃油修正→查进气密封→量燃油压力→查氧传感器波形",
                  "空气流量计/氧传感器/燃油系统"),
        "氧传感器": ("氧传感器老化中毒、线路断路短路、排气漏气、混合气长期过稀过浓连累",
                   "看数据流电压是否在0.1~0.9V间跳变→查插头和线路→查排气密封→再换传感器",
                   "氧传感器"),
        "氧传感器加热": ("加热丝断、加热供电保险/继电器、线路断路、插头氧化",
                       "量加热端子供电和接地→量加热丝电阻（常温几欧到十几欧）→查保险",
                       "氧传感器/保险/继电器"),
        "催化": ("三元催化老化中毒、长期失火或混合气异常烧坏、后氧传感器失准、排气漏气",
                 "先排除失火和混合气问题→对比前后氧传感器波形→测排气背压→再判定催化",
                 "三元催化转化器/后氧传感器"),
        "EVAP": ("油箱盖没拧紧/密封圈老化、炭罐电磁阀卡滞、管路裂纹脱落、炭罐饱和",
                 "先拧紧或换油箱盖清码观察→查炭罐电磁阀通断→烟雾测漏管路",
                 "油箱盖/活性炭罐/炭罐电磁阀/管路"),
        "EGR": ("EGR阀积碳卡滞、真空管脱落、位置传感器故障、排气背压异常",
                "拆看积碳卡滞→手动/数据流驱动看开度反馈→查真空管和线路",
                "EGR阀/位置传感器"),
        "节气门": ("节气门积碳、位置传感器磨损、线路插头、电子节气门电机或匹配丢失",
                  "先清洗并做匹配学习→看两路位置信号是否同步变化→查插头供电接地",
                  "节气门总成/位置传感器"),
        "进气计量": ("空气流量计/进气压力传感器脏污损坏、进气漏气、线路供电接地、空滤堵塞",
                   "查空滤和进气管密封→看数据流与转速是否对应→量供电接地信号→清洗或更换传感器",
                   "空气流量计/进气压力传感器/空滤"),
        "温度传感器": ("传感器本身漂移开路、插头进水氧化、线路断路、实际温度确实异常（节温器/风扇）",
                     "冷车时核对读数与环境温度→量传感器电阻随温度变化→查插头线路",
                     "温度传感器/节温器"),
        "冷却系统": ("节温器卡滞、冷却液不足、水泵效率低、风扇不转、散热器堵、传感器报假",
                   "先看液位和实际水温→查风扇启停→摸上下水管温差判节温器→查水泵散热器",
                   "节温器/水泵/散热器/冷却风扇"),
        "冷却风扇": ("风扇电机坏、继电器/保险、线路接地、控制模块输出、温度传感器信号异常",
                   "直接给风扇供电试转→查继电器保险→量控制信号和接地",
                   "冷却风扇电机/继电器"),
        "正时": ("正时链条拉长/跳齿、凸轮轴调节阀卡滞或滤网堵、机油压力低/油品差、传感器信号问题",
                 "先查机油液位油品和压力→查调节阀及滤网→对正时标记→看凸轮轴目标与实际角度数据流",
                 "正时链条套件/凸轮轴调节阀/机油"),
        "曲轴凸轮": ("传感器损坏、插头进油进水、线路断路、信号盘脏污变形、间隙不对、供电接地异常",
                   "看数据流转速信号有无→查插头（宝马等车型插头进油常见）→量供电接地→示波器看波形",
                   "曲轴/凸轮轴位置传感器"),
        "点火线圈": ("线圈老化击穿、火花塞间隙过大连累、供电接地、控制信号线、插头松动",
                   "对调线圈看故障跟不跟走→查火花塞→量供电接地和触发信号",
                   "点火线圈/火花塞"),
        "喷油嘴": ("喷油嘴线圈断路短路、插头线路、驱动模块、喷油嘴堵塞滴漏（电路码多为电气问题）",
                  "量喷油嘴电阻对比各缸→查插头供电和控制线→听诊器听工作声",
                  "喷油嘴"),
        "燃油供给": ("燃油泵弱、燃油滤清器堵、油轨压力传感器失准、继电器供电、油箱液位传感器问题",
                   "量燃油压力和保持压力→查滤清器→查泵供电电流→核对压力传感器读数",
                   "燃油泵/燃油滤清器/压力传感器"),
        "涡轮增压": ("增压管路漏气、旁通阀/泄压阀卡滞、增压压力传感器失准、涡轮本身磨损、真空管脱落",
                   "查增压管路卡箍中冷器密封→看目标与实际增压数据流→查旁通阀动作",
                   "涡轮增压器/旁通阀/增压管路"),
        "二次空气": ("二次空气泵不转、切换阀卡滞、管路脱落、继电器保险",
                   "冷启动听泵是否工作→查继电器保险供电→查阀和管路",
                   "二次空气泵/切换阀"),
        "排气": ("排气压力传感器/控制阀故障、管路堵塞、线路问题、三元或消声器堵塞",
                 "量排气背压→查传感器管路是否堵→查控制阀动作和线路",
                 "排气压力传感器/三元催化"),
        "怠速": ("节气门积碳、怠速马达卡滞、进气漏气、空调/转向负荷信号、匹配丢失",
                 "清洗节气门并匹配→查进气漏气→看目标怠速与实际转速数据流",
                 "节气门/怠速马达"),
        "车速": ("车速传感器损坏、线路插头、信号盘、仪表或模块通讯问题",
                 "看数据流车速与仪表是否一致→查传感器供电信号→查线路",
                 "车速传感器"),
        "机油压力": ("机油液位低、机油泵磨损、集滤器堵、压力传感器/开关坏、机油粘度不对、轴瓦间隙大",
                   "先停机查液位！机械表实测油压→传感器读数对比→查集滤器和机油泵。油压真低不要继续开",
                   "机油泵/机油压力传感器/机油"),
        "电压": ("发电机不发电/发电过高、电瓶老化、搭铁不良、皮带打滑、线路压降大",
                 "量电瓶静态和启动后电压（充电约13.5~14.8V）→查搭铁和桩头→查皮带发电机",
                 "发电机/电瓶/搭铁线"),
        "起动充电": ("起动机/继电器、发电机及调节器、电瓶亏电、线路搭铁、点火开关信号",
                   "量电瓶电压和启动压降→查继电器吸合与供电→查发电机输出",
                   "起动机/发电机/电瓶"),
        "空调": ("空调离合器线圈、继电器保险、压力开关信号、线路、压缩机卡滞",
                 "查冷媒压力→量离合器供电→查继电器保险和压力开关状态",
                 "空调压缩机离合器/继电器"),
        "电路通用": ("保险、继电器、供电/接地不良、线路断路短路、插头氧化、模块本身",
                   "先查相关保险→量供电接地压降→摇线束看故障是否变化→再怀疑模块",
                   "保险/继电器/线束"),
        "通讯": ("模块供电接地、CAN线断路短路、某个模块拖垮总线、电瓶电压低、插头进水",
                 "先量电瓶电压和模块供电接地→量CAN高低线电压和终端电阻（断电约60欧）→逐个拔模块隔离",
                 "控制模块/CAN线束/电瓶"),
        "变速箱": ("变速箱油液位/油质、电磁阀卡滞损坏、线路插头进油、传感器信号、机械磨损打滑",
                   "先查油位油质和油温→看数据流档位与转速比→查电磁阀电阻和插头→清码路试记录复现条件",
                   "变速箱油/电磁阀/传感器"),
        "ABS轮速": ("轮速传感器脏污损坏、信号齿圈锈蚀开裂、线路断路、轴承间隙大、插头进水",
                   "看四轮数据流低速是否一致→查传感器和齿圈外观→量传感器信号/电阻",
                   "轮速传感器/信号齿圈/轮毂轴承"),
        "发动机通用": ("实际工况异常或传感器信号问题，需结合数据流判断",
                     "先看相关数据流是否真实→查传感器和线路→清码复现确认",
                     "相关传感器"),
    ]

    static func lookup(_ code: String) -> FaultInfo? {
        let c = code.uppercased().trimmingCharacters(in: .whitespaces)
        return all.first { $0.code == c }
    }

    /// 从文字里提取疑似故障码：通用码 P/B/C/U+4位，及6位十六进制厂家码（单独标注疑似）
    static func extractCodes(from texts: [String]) -> (generic: [String], suspected: [String]) {
        let joined = texts.joined(separator: " ").uppercased()
        var generic: [String] = []
        var suspected: [String] = []
        if let regex = try? NSRegularExpression(pattern: "\\b[PBCU][0-9A-F]{4}\\b") {
            let ns = joined as NSString
            for m in regex.matches(in: joined, range: NSRange(location: 0, length: ns.length)) {
                let code = ns.substring(with: m.range)
                if !generic.contains(code) { generic.append(code) }
            }
        }
        if let regex = try? NSRegularExpression(pattern: "\\b[0-9A-F]{6}\\b") {
            let ns = joined as NSString
            for m in regex.matches(in: joined, range: NSRange(location: 0, length: ns.length)) {
                let code = ns.substring(with: m.range)
                // 至少含一个字母一个数字，过滤纯数字（里程/日期等）
                if code.contains(where: { $0.isLetter }) && code.contains(where: { $0.isNumber }),
                   !suspected.contains(code) {
                    suspected.append(code)
                }
            }
        }
        return (generic, suspected)
    }

    static let all: [FaultInfo] = [
        .init("P0010", "进气凸轮轴位置执行器电路（1缸组）", "正时"),
        .init("P0011", "进气凸轮轴正时过提前或系统性能（1缸组）", "正时"),
        .init("P0012", "进气凸轮轴正时过延迟（1缸组）", "正时"),
        .init("P0013", "排气凸轮轴位置执行器电路（1缸组）", "正时"),
        .init("P0014", "排气凸轮轴正时过提前或系统性能（1缸组）", "正时"),
        .init("P0015", "排气凸轮轴正时过延迟（1缸组）", "正时"),
        .init("P0016", "曲轴与凸轮轴位置相关性（1缸组传感器A）", "正时"),
        .init("P0017", "曲轴与凸轮轴位置相关性（1缸组传感器B）", "正时"),
        .init("P0018", "曲轴与凸轮轴位置相关性（2缸组传感器A）", "正时"),
        .init("P0019", "曲轴与凸轮轴位置相关性（2缸组传感器B）", "正时"),
        .init("P0030", "氧传感器加热器控制电路（1缸组传感器1）", "氧传感器加热"),
        .init("P0031", "氧传感器加热器控制电路低（1缸组传感器1）", "氧传感器加热"),
        .init("P0032", "氧传感器加热器控制电路高（1缸组传感器1）", "氧传感器加热"),
        .init("P0035", "氧传感器加热器控制电路（1缸组传感器2）", "氧传感器加热"),
        .init("P0036", "氧传感器加热器控制电路低（1缸组传感器2）", "氧传感器加热"),
        .init("P0037", "氧传感器加热器控制电路高（1缸组传感器2）", "氧传感器加热"),
        .init("P0050", "氧传感器加热器控制电路（2缸组传感器1）", "氧传感器加热"),
        .init("P0051", "氧传感器加热器控制电路低（2缸组传感器1）", "氧传感器加热"),
        .init("P0052", "氧传感器加热器控制电路高（2缸组传感器1）", "氧传感器加热"),
        .init("P0055", "氧传感器加热器控制电路（2缸组传感器2）", "氧传感器加热"),
        .init("P0056", "氧传感器加热器控制电路低（2缸组传感器2）", "氧传感器加热"),
        .init("P0057", "氧传感器加热器控制电路高（2缸组传感器2）", "氧传感器加热"),
        .init("P0068", "进气压力/空气流量与节气门位置相关性", "进气计量"),
        .init("P0100", "空气流量传感器电路", "进气计量"),
        .init("P0101", "空气流量传感器电路范围/性能", "进气计量"),
        .init("P0102", "空气流量传感器电路输入低", "进气计量"),
        .init("P0103", "空气流量传感器电路输入高", "进气计量"),
        .init("P0104", "空气流量传感器电路间歇", "进气计量"),
        .init("P0105", "进气压力传感器电路", "进气计量"),
        .init("P0106", "进气压力传感器电路范围/性能", "进气计量"),
        .init("P0107", "进气压力传感器电路输入低", "进气计量"),
        .init("P0108", "进气压力传感器电路输入高", "进气计量"),
        .init("P0109", "进气压力传感器电路间歇", "进气计量"),
        .init("P0110", "进气温度传感器电路", "温度传感器"),
        .init("P0111", "进气温度传感器电路范围/性能", "温度传感器"),
        .init("P0112", "进气温度传感器电路输入低", "温度传感器"),
        .init("P0113", "进气温度传感器电路输入高", "温度传感器"),
        .init("P0114", "进气温度传感器电路间歇", "温度传感器"),
        .init("P0115", "冷却液温度传感器电路", "温度传感器"),
        .init("P0116", "冷却液温度传感器电路范围/性能", "温度传感器"),
        .init("P0117", "冷却液温度传感器电路输入低", "温度传感器"),
        .init("P0118", "冷却液温度传感器电路输入高", "温度传感器"),
        .init("P0119", "冷却液温度传感器电路间歇", "温度传感器"),
        .init("P0120", "节气门位置传感器A电路", "节气门"),
        .init("P0121", "节气门位置传感器A电路范围/性能", "节气门"),
        .init("P0122", "节气门位置传感器A电路输入低", "节气门"),
        .init("P0123", "节气门位置传感器A电路输入高", "节气门"),
        .init("P0124", "节气门位置传感器A电路间歇", "节气门"),
        .init("P0220", "节气门位置传感器B电路", "节气门"),
        .init("P0221", "节气门位置传感器B电路范围/性能", "节气门"),
        .init("P0222", "节气门位置传感器B电路输入低", "节气门"),
        .init("P0223", "节气门位置传感器B电路输入高", "节气门"),
        .init("P0224", "节气门位置传感器B电路间歇", "节气门"),
        .init("P0225", "节气门位置传感器C电路", "节气门"),
        .init("P0226", "节气门位置传感器C电路范围/性能", "节气门"),
        .init("P0227", "节气门位置传感器C电路输入低", "节气门"),
        .init("P0228", "节气门位置传感器C电路输入高", "节气门"),
        .init("P0229", "节气门位置传感器C电路间歇", "节气门"),
        .init("P0180", "燃油温度传感器A电路", "温度传感器"),
        .init("P0181", "燃油温度传感器A电路范围/性能", "温度传感器"),
        .init("P0182", "燃油温度传感器A电路输入低", "温度传感器"),
        .init("P0183", "燃油温度传感器A电路输入高", "温度传感器"),
        .init("P0184", "燃油温度传感器A电路间歇", "温度传感器"),
        .init("P0190", "燃油油轨压力传感器电路", "燃油供给"),
        .init("P0191", "燃油油轨压力传感器电路范围/性能", "燃油供给"),
        .init("P0192", "燃油油轨压力传感器电路输入低", "燃油供给"),
        .init("P0193", "燃油油轨压力传感器电路输入高", "燃油供给"),
        .init("P0194", "燃油油轨压力传感器电路间歇", "燃油供给"),
        .init("P0450", "蒸发排放压力传感器电路", "EVAP"),
        .init("P0451", "蒸发排放压力传感器电路范围/性能", "EVAP"),
        .init("P0452", "蒸发排放压力传感器电路输入低", "EVAP"),
        .init("P0453", "蒸发排放压力传感器电路输入高", "EVAP"),
        .init("P0454", "蒸发排放压力传感器电路间歇", "EVAP"),
        .init("P0460", "燃油液位传感器A电路", "燃油供给"),
        .init("P0461", "燃油液位传感器A电路范围/性能", "燃油供给"),
        .init("P0462", "燃油液位传感器A电路输入低", "燃油供给"),
        .init("P0463", "燃油液位传感器A电路输入高", "燃油供给"),
        .init("P0464", "燃油液位传感器A电路间歇", "燃油供给"),
        .init("P0465", "蒸发排放净化流量传感器电路", "EVAP"),
        .init("P0466", "蒸发排放净化流量传感器电路范围/性能", "EVAP"),
        .init("P0467", "蒸发排放净化流量传感器电路输入低", "EVAP"),
        .init("P0468", "蒸发排放净化流量传感器电路输入高", "EVAP"),
        .init("P0469", "蒸发排放净化流量传感器电路间歇", "EVAP"),
        .init("P0470", "排气压力传感器电路", "进气计量"),
        .init("P0471", "排气压力传感器电路范围/性能", "进气计量"),
        .init("P0472", "排气压力传感器电路输入低", "进气计量"),
        .init("P0473", "排气压力传感器电路输入高", "进气计量"),
        .init("P0474", "排气压力传感器电路间歇", "进气计量"),
        .init("P0125", "冷却液温度不足以进入闭环燃油控制", "温度传感器"),
        .init("P0128", "节温器故障（冷却液温度低于调节温度）", "冷却系统"),
        .init("P0130", "氧传感器电路（1缸组传感器1）", "氧传感器"),
        .init("P0131", "氧传感器电路电压低（1缸组传感器1）", "氧传感器"),
        .init("P0132", "氧传感器电路电压高（1缸组传感器1）", "氧传感器"),
        .init("P0133", "氧传感器响应慢（1缸组传感器1）", "氧传感器"),
        .init("P0134", "氧传感器无活动（未检测到）（1缸组传感器1）", "氧传感器"),
        .init("P0135", "氧传感器加热器电路（1缸组传感器1）", "氧传感器加热"),
        .init("P0136", "氧传感器电路（1缸组传感器2）", "氧传感器"),
        .init("P0137", "氧传感器电路电压低（1缸组传感器2）", "氧传感器"),
        .init("P0138", "氧传感器电路电压高（1缸组传感器2）", "氧传感器"),
        .init("P0139", "氧传感器响应慢（1缸组传感器2）", "氧传感器"),
        .init("P0140", "氧传感器无活动（未检测到）（1缸组传感器2）", "氧传感器"),
        .init("P0141", "氧传感器加热器电路（1缸组传感器2）", "氧传感器加热"),
        .init("P0142", "氧传感器电路（1缸组传感器3）", "氧传感器"),
        .init("P0143", "氧传感器电路电压低（1缸组传感器3）", "氧传感器"),
        .init("P0144", "氧传感器电路电压高（1缸组传感器3）", "氧传感器"),
        .init("P0145", "氧传感器响应慢（1缸组传感器3）", "氧传感器"),
        .init("P0146", "氧传感器无活动（未检测到）（1缸组传感器3）", "氧传感器"),
        .init("P0147", "氧传感器加热器电路（1缸组传感器3）", "氧传感器加热"),
        .init("P0150", "氧传感器电路（2缸组传感器1）", "氧传感器"),
        .init("P0151", "氧传感器电路电压低（2缸组传感器1）", "氧传感器"),
        .init("P0152", "氧传感器电路电压高（2缸组传感器1）", "氧传感器"),
        .init("P0153", "氧传感器响应慢（2缸组传感器1）", "氧传感器"),
        .init("P0154", "氧传感器无活动（未检测到）（2缸组传感器1）", "氧传感器"),
        .init("P0155", "氧传感器加热器电路（2缸组传感器1）", "氧传感器加热"),
        .init("P0156", "氧传感器电路（2缸组传感器2）", "氧传感器"),
        .init("P0157", "氧传感器电路电压低（2缸组传感器2）", "氧传感器"),
        .init("P0158", "氧传感器电路电压高（2缸组传感器2）", "氧传感器"),
        .init("P0159", "氧传感器响应慢（2缸组传感器2）", "氧传感器"),
        .init("P0160", "氧传感器无活动（未检测到）（2缸组传感器2）", "氧传感器"),
        .init("P0161", "氧传感器加热器电路（2缸组传感器2）", "氧传感器加热"),
        .init("P0162", "氧传感器电路（2缸组传感器3）", "氧传感器"),
        .init("P0163", "氧传感器电路电压低（2缸组传感器3）", "氧传感器"),
        .init("P0164", "氧传感器电路电压高（2缸组传感器3）", "氧传感器"),
        .init("P0165", "氧传感器响应慢（2缸组传感器3）", "氧传感器"),
        .init("P0166", "氧传感器无活动（未检测到）（2缸组传感器3）", "氧传感器"),
        .init("P0167", "氧传感器加热器电路（2缸组传感器3）", "氧传感器加热"),
        .init("P0170", "燃油修正故障（1缸组）", "混合气"),
        .init("P0171", "系统过稀（1缸组）", "混合气稀"),
        .init("P0172", "系统过浓（1缸组）", "混合气浓"),
        .init("P0173", "燃油修正故障（2缸组）", "混合气"),
        .init("P0174", "系统过稀（2缸组）", "混合气稀"),
        .init("P0175", "系统过浓（2缸组）", "混合气浓"),
        .init("P0200", "喷油嘴电路/开路", "喷油嘴"),
        .init("P0201", "1缸喷油嘴电路/开路", "喷油嘴"),
        .init("P0202", "2缸喷油嘴电路/开路", "喷油嘴"),
        .init("P0203", "3缸喷油嘴电路/开路", "喷油嘴"),
        .init("P0204", "4缸喷油嘴电路/开路", "喷油嘴"),
        .init("P0205", "5缸喷油嘴电路/开路", "喷油嘴"),
        .init("P0206", "6缸喷油嘴电路/开路", "喷油嘴"),
        .init("P0207", "7缸喷油嘴电路/开路", "喷油嘴"),
        .init("P0208", "8缸喷油嘴电路/开路", "喷油嘴"),
        .init("P0209", "9缸喷油嘴电路/开路", "喷油嘴"),
        .init("P0210", "10缸喷油嘴电路/开路", "喷油嘴"),
        .init("P0211", "11缸喷油嘴电路/开路", "喷油嘴"),
        .init("P0212", "12缸喷油嘴电路/开路", "喷油嘴"),
        .init("P0217", "发动机过热状态", "冷却系统"),
        .init("P0219", "发动机超速状态", "发动机通用"),
        .init("P0230", "燃油泵主电路故障", "燃油供给"),
        .init("P0234", "发动机增压过高状态", "涡轮增压"),
        .init("P0243", "涡轮增压废气旁通电磁阀A电路", "涡轮增压"),
        .init("P0261", "1缸喷油嘴电路低", "喷油嘴"),
        .init("P0262", "1缸喷油嘴电路高", "喷油嘴"),
        .init("P0263", "2缸喷油嘴电路低", "喷油嘴"),
        .init("P0264", "2缸喷油嘴电路高", "喷油嘴"),
        .init("P0265", "3缸喷油嘴电路低", "喷油嘴"),
        .init("P0266", "3缸喷油嘴电路高", "喷油嘴"),
        .init("P0267", "4缸喷油嘴电路低", "喷油嘴"),
        .init("P0268", "4缸喷油嘴电路高", "喷油嘴"),
        .init("P0269", "5缸喷油嘴电路低", "喷油嘴"),
        .init("P0270", "5缸喷油嘴电路高", "喷油嘴"),
        .init("P0271", "6缸喷油嘴电路低", "喷油嘴"),
        .init("P0272", "6缸喷油嘴电路高", "喷油嘴"),
        .init("P0300", "随机/多缸失火", "失火"),
        .init("P0301", "1缸失火", "失火"),
        .init("P0302", "2缸失火", "失火"),
        .init("P0303", "3缸失火", "失火"),
        .init("P0304", "4缸失火", "失火"),
        .init("P0305", "5缸失火", "失火"),
        .init("P0306", "6缸失火", "失火"),
        .init("P0307", "7缸失火", "失火"),
        .init("P0308", "8缸失火", "失火"),
        .init("P0309", "9缸失火", "失火"),
        .init("P0310", "10缸失火", "失火"),
        .init("P0311", "11缸失火", "失火"),
        .init("P0312", "12缸失火", "失火"),
        .init("P0320", "点火/分电器发动机转速输入电路", "曲轴凸轮"),
        .init("P0325", "爆震传感器1（1缸组）电路", "曲轴凸轮"),
        .init("P0326", "爆震传感器1（1缸组）电路范围/性能", "曲轴凸轮"),
        .init("P0327", "爆震传感器1（1缸组）电路输入低", "曲轴凸轮"),
        .init("P0328", "爆震传感器1（1缸组）电路输入高", "曲轴凸轮"),
        .init("P0329", "爆震传感器1（1缸组）电路间歇", "曲轴凸轮"),
        .init("P0330", "爆震传感器2（2缸组）电路", "曲轴凸轮"),
        .init("P0331", "爆震传感器2（2缸组）电路范围/性能", "曲轴凸轮"),
        .init("P0332", "爆震传感器2（2缸组）电路输入低", "曲轴凸轮"),
        .init("P0333", "爆震传感器2（2缸组）电路输入高", "曲轴凸轮"),
        .init("P0334", "爆震传感器2（2缸组）电路间歇", "曲轴凸轮"),
        .init("P0335", "曲轴位置传感器A电路", "曲轴凸轮"),
        .init("P0336", "曲轴位置传感器A电路范围/性能", "曲轴凸轮"),
        .init("P0337", "曲轴位置传感器A无信号", "曲轴凸轮"),
        .init("P0338", "曲轴位置传感器A电路输入高", "曲轴凸轮"),
        .init("P0339", "曲轴位置传感器A电路间歇", "曲轴凸轮"),
        .init("P0340", "凸轮轴位置传感器A（1缸组）电路", "曲轴凸轮"),
        .init("P0341", "凸轮轴位置传感器A（1缸组）电路范围/性能", "曲轴凸轮"),
        .init("P0342", "凸轮轴位置传感器A（1缸组）电路输入低", "曲轴凸轮"),
        .init("P0343", "凸轮轴位置传感器A（1缸组）电路输入高", "曲轴凸轮"),
        .init("P0344", "凸轮轴位置传感器A（1缸组）电路间歇", "曲轴凸轮"),
        .init("P0345", "凸轮轴位置传感器A（2缸组）电路", "曲轴凸轮"),
        .init("P0346", "凸轮轴位置传感器A（2缸组）电路范围/性能", "曲轴凸轮"),
        .init("P0347", "凸轮轴位置传感器A（2缸组）电路输入低", "曲轴凸轮"),
        .init("P0348", "凸轮轴位置传感器A（2缸组）电路输入高", "曲轴凸轮"),
        .init("P0349", "凸轮轴位置传感器A（2缸组）电路间歇", "曲轴凸轮"),
        .init("P0350", "点火线圈主/次级电路", "点火线圈"),
        .init("P0351", "1缸点火线圈主/次级电路", "点火线圈"),
        .init("P0352", "2缸点火线圈主/次级电路", "点火线圈"),
        .init("P0353", "3缸点火线圈主/次级电路", "点火线圈"),
        .init("P0354", "4缸点火线圈主/次级电路", "点火线圈"),
        .init("P0355", "5缸点火线圈主/次级电路", "点火线圈"),
        .init("P0356", "6缸点火线圈主/次级电路", "点火线圈"),
        .init("P0357", "7缸点火线圈主/次级电路", "点火线圈"),
        .init("P0358", "8缸点火线圈主/次级电路", "点火线圈"),
        .init("P0359", "9缸点火线圈主/次级电路", "点火线圈"),
        .init("P0360", "10缸点火线圈主/次级电路", "点火线圈"),
        .init("P0361", "11缸点火线圈主/次级电路", "点火线圈"),
        .init("P0362", "12缸点火线圈主/次级电路", "点火线圈"),
        .init("P0370", "正时参考高分辨率信号A故障", "正时"),
        .init("P0400", "废气再循环流量故障", "EGR"),
        .init("P0401", "废气再循环流量不足", "EGR"),
        .init("P0402", "废气再循环流量过大", "EGR"),
        .init("P0403", "废气再循环控制电路", "EGR"),
        .init("P0404", "废气再循环控制电路范围/性能", "EGR"),
        .init("P0405", "废气再循环传感器A电路低", "EGR"),
        .init("P0406", "废气再循环传感器A电路高", "EGR"),
        .init("P0410", "二次空气喷射系统故障", "二次空气"),
        .init("P0411", "二次空气喷射流量不正确", "二次空气"),
        .init("P0412", "二次空气切换阀A电路", "二次空气"),
        .init("P0413", "二次空气切换阀A电路开路", "二次空气"),
        .init("P0414", "二次空气切换阀A电路短路", "二次空气"),
        .init("P0415", "二次空气切换阀B电路", "二次空气"),
        .init("P0416", "二次空气切换阀B电路开路", "二次空气"),
        .init("P0417", "二次空气切换阀B电路短路", "二次空气"),
        .init("P0420", "催化转化器效率低于阈值（1缸组）", "催化"),
        .init("P0421", "暖机催化转化器效率低于阈值（1缸组）", "催化"),
        .init("P0422", "主催化转化器效率低于阈值（1缸组）", "催化"),
        .init("P0430", "催化转化器效率低于阈值（2缸组）", "催化"),
        .init("P0431", "暖机催化转化器效率低于阈值（2缸组）", "催化"),
        .init("P0432", "主催化转化器效率低于阈值（2缸组）", "催化"),
        .init("P0440", "蒸发排放控制系统故障", "EVAP"),
        .init("P0441", "蒸发排放净化流量不正确", "EVAP"),
        .init("P0442", "蒸发排放系统泄漏（小泄漏）", "EVAP"),
        .init("P0443", "蒸发排放净化控制阀电路", "EVAP"),
        .init("P0444", "蒸发排放净化控制阀电路开路", "EVAP"),
        .init("P0445", "蒸发排放净化控制阀电路短路", "EVAP"),
        .init("P0446", "蒸发排放通风控制电路", "EVAP"),
        .init("P0447", "蒸发排放通风控制电路开路", "EVAP"),
        .init("P0448", "蒸发排放通风控制电路短路", "EVAP"),
        .init("P0449", "蒸发排放通风阀/电磁阀电路", "EVAP"),
        .init("P0455", "蒸发排放系统泄漏（大泄漏/无净化流量）", "EVAP"),
        .init("P0456", "蒸发排放系统泄漏（极小泄漏）", "EVAP"),
        .init("P0457", "蒸发排放系统泄漏（油箱盖松动/脱落）", "EVAP"),
        .init("P0475", "排气压力控制阀A", "排气"),
        .init("P0476", "排气压力控制阀A范围/性能", "排气"),
        .init("P0477", "排气压力控制阀A低", "排气"),
        .init("P0478", "排气压力控制阀A高", "排气"),
        .init("P0479", "排气压力控制阀A间歇", "排气"),
        .init("P0480", "冷却风扇1控制电路", "冷却风扇"),
        .init("P0481", "冷却风扇2控制电路", "冷却风扇"),
        .init("P0482", "冷却风扇3控制电路", "冷却风扇"),
        .init("P0483", "冷却风扇合理性检查故障", "冷却风扇"),
        .init("P0484", "冷却风扇电路电流过大", "冷却风扇"),
        .init("P0485", "冷却风扇电源/接地电路", "冷却风扇"),
        .init("P0500", "车速传感器A", "车速"),
        .init("P0501", "车速传感器A范围/性能", "车速"),
        .init("P0502", "车速传感器A电路输入低", "车速"),
        .init("P0503", "车速传感器A电路高/间歇/不稳定", "车速"),
        .init("P0505", "怠速控制系统故障", "怠速"),
        .init("P0506", "怠速转速低于预期", "怠速"),
        .init("P0507", "怠速转速高于预期", "怠速"),
        .init("P0510", "闭合节气门位置开关故障", "怠速"),
        .init("P0520", "机油压力传感器/开关电路", "机油压力"),
        .init("P0521", "机油压力传感器范围/性能", "机油压力"),
        .init("P0522", "机油压力传感器电路低", "机油压力"),
        .init("P0523", "机油压力传感器电路高", "机油压力"),
        .init("P0524", "机油压力过低", "机油压力"),
        .init("P0560", "系统电压故障", "电压"),
        .init("P0561", "系统电压不稳定", "电压"),
        .init("P0562", "系统电压过低", "电压"),
        .init("P0563", "系统电压过高", "电压"),
        .init("P0600", "串行通讯链路故障", "通讯"),
        .init("P0601", "内部控制模块存储器校验和错误", "通讯"),
        .init("P0602", "控制模块编程错误", "通讯"),
        .init("P0603", "内部控制模块保持存储器错误", "通讯"),
        .init("P0604", "内部控制模块随机存储器错误", "通讯"),
        .init("P0605", "内部控制模块只读存储器错误", "通讯"),
        .init("P0606", "处理器故障", "通讯"),
        .init("P0615", "起动机继电器电路", "起动充电"),
        .init("P0616", "起动机继电器电路低", "起动充电"),
        .init("P0617", "起动机继电器电路高", "起动充电"),
        .init("P0620", "发电机控制电路", "起动充电"),
        .init("P0621", "发电机L端子电路", "起动充电"),
        .init("P0622", "发电机F端子电路", "起动充电"),
        .init("P0638", "节气门执行器控制范围/性能（1缸组）", "节气门"),
        .init("P0645", "空调离合器继电器控制电路", "空调"),
        .init("P0646", "空调离合器继电器控制电路低", "空调"),
        .init("P0647", "空调离合器继电器控制电路高", "空调"),
        .init("P0650", "故障指示灯控制电路", "电路通用"),
        .init("P0651", "传感器参考电压B电路开路", "电路通用"),
        .init("P0652", "传感器参考电压B电路低", "电路通用"),
        .init("P0653", "传感器参考电压B电路高", "电路通用"),
        .init("P0685", "发动机控制模块电源继电器控制电路开路", "电路通用"),
        .init("P0686", "发动机控制模块电源继电器控制电路低", "电路通用"),
        .init("P0687", "发动机控制模块电源继电器控制电路高", "电路通用"),
        .init("P0700", "变速箱控制系统（请求点亮故障灯）", "变速箱"),
        .init("P0705", "变速箱档位传感器A电路", "变速箱"),
        .init("P0706", "变速箱档位传感器A电路范围/性能", "变速箱"),
        .init("P0707", "变速箱档位传感器A电路输入低", "变速箱"),
        .init("P0708", "变速箱档位传感器A电路输入高", "变速箱"),
        .init("P0709", "变速箱档位传感器A电路间歇", "变速箱"),
        .init("P0710", "变速箱油温传感器A电路", "变速箱"),
        .init("P0711", "变速箱油温传感器A电路范围/性能", "变速箱"),
        .init("P0712", "变速箱油温传感器A电路输入低", "变速箱"),
        .init("P0713", "变速箱油温传感器A电路输入高", "变速箱"),
        .init("P0714", "变速箱油温传感器A电路间歇", "变速箱"),
        .init("P0715", "涡轮/输入轴转速传感器A电路", "变速箱"),
        .init("P0716", "涡轮/输入轴转速传感器A电路范围/性能", "变速箱"),
        .init("P0717", "涡轮/输入轴转速传感器A无信号", "变速箱"),
        .init("P0718", "涡轮/输入轴转速传感器A电路输入高", "变速箱"),
        .init("P0719", "涡轮/输入轴转速传感器A电路间歇", "变速箱"),
        .init("P0720", "输出轴转速传感器电路", "变速箱"),
        .init("P0721", "输出轴转速传感器电路范围/性能", "变速箱"),
        .init("P0722", "输出轴转速传感器无信号", "变速箱"),
        .init("P0723", "输出轴转速传感器电路输入高", "变速箱"),
        .init("P0724", "输出轴转速传感器电路间歇", "变速箱"),
        .init("P0725", "发动机转速输入电路电路", "变速箱"),
        .init("P0726", "发动机转速输入电路电路范围/性能", "变速箱"),
        .init("P0727", "发动机转速输入电路无信号", "变速箱"),
        .init("P0728", "发动机转速输入电路电路输入高", "变速箱"),
        .init("P0729", "发动机转速输入电路电路间歇", "变速箱"),
        .init("P0730", "传动比不正确", "变速箱"),
        .init("P0731", "一档传动比不正确", "变速箱"),
        .init("P0732", "二档传动比不正确", "变速箱"),
        .init("P0733", "三档传动比不正确", "变速箱"),
        .init("P0734", "四档传动比不正确", "变速箱"),
        .init("P0735", "五档传动比不正确", "变速箱"),
        .init("P0736", "倒档传动比不正确", "变速箱"),
        .init("P0740", "液力变矩器离合器电路", "变速箱"),
        .init("P0741", "液力变矩器离合器卡滞断开", "变速箱"),
        .init("P0742", "液力变矩器离合器卡滞接合", "变速箱"),
        .init("P0743", "液力变矩器离合器电路电气故障", "变速箱"),
        .init("P0744", "液力变矩器离合器电路间歇", "变速箱"),
        .init("P0750", "换挡电磁阀A电路", "变速箱"),
        .init("P0751", "换挡电磁阀A性能/卡滞断开", "变速箱"),
        .init("P0752", "换挡电磁阀A卡滞接合", "变速箱"),
        .init("P0753", "换挡电磁阀A电路电气故障", "变速箱"),
        .init("P0754", "换挡电磁阀A电路间歇", "变速箱"),
        .init("P0755", "换挡电磁阀B电路", "变速箱"),
        .init("P0756", "换挡电磁阀B性能/卡滞断开", "变速箱"),
        .init("P0757", "换挡电磁阀B卡滞接合", "变速箱"),
        .init("P0758", "换挡电磁阀B电路电气故障", "变速箱"),
        .init("P0759", "换挡电磁阀B电路间歇", "变速箱"),
        .init("P0760", "换挡电磁阀C电路", "变速箱"),
        .init("P0761", "换挡电磁阀C性能/卡滞断开", "变速箱"),
        .init("P0762", "换挡电磁阀C卡滞接合", "变速箱"),
        .init("P0763", "换挡电磁阀C电路电气故障", "变速箱"),
        .init("P0764", "换挡电磁阀C电路间歇", "变速箱"),
        .init("P0765", "换挡电磁阀D电路", "变速箱"),
        .init("P0766", "换挡电磁阀D性能/卡滞断开", "变速箱"),
        .init("P0767", "换挡电磁阀D卡滞接合", "变速箱"),
        .init("P0768", "换挡电磁阀D电路电气故障", "变速箱"),
        .init("P0769", "换挡电磁阀D电路间歇", "变速箱"),
        .init("P0770", "换挡电磁阀E电路", "变速箱"),
        .init("P0771", "换挡电磁阀E性能/卡滞断开", "变速箱"),
        .init("P0772", "换挡电磁阀E卡滞接合", "变速箱"),
        .init("P0773", "换挡电磁阀E电路电气故障", "变速箱"),
        .init("P0774", "换挡电磁阀E电路间歇", "变速箱"),
        .init("P0780", "换挡故障", "变速箱"),
        .init("P0781", "1-2档换挡故障", "变速箱"),
        .init("P0782", "2-3档换挡故障", "变速箱"),
        .init("P0783", "3-4档换挡故障", "变速箱"),
        .init("P0784", "4-5档换挡故障", "变速箱"),
        .init("P0850", "驻车/空挡开关输入电路", "变速箱"),
        .init("P0851", "驻车/空挡开关输入电路低", "变速箱"),
        .init("P0852", "驻车/空挡开关输入电路高", "变速箱"),
        .init("C0035", "左前轮速传感器电路", "ABS轮速"),
        .init("C0040", "右前轮速传感器电路", "ABS轮速"),
        .init("C0045", "左后轮速传感器电路", "ABS轮速"),
        .init("C0050", "右后轮速传感器电路", "ABS轮速"),
        .init("C0110", "ABS泵电机电路", "ABS轮速"),
        .init("C0121", "ABS阀继电器电路", "ABS轮速"),
        .init("C0161", "ABS/牵引力控制制动开关电路", "ABS轮速"),
        .init("U0001", "高速CAN通讯总线", "通讯"),
        .init("U0073", "控制模块通讯总线关闭", "通讯"),
        .init("U0100", "与发动机控制模块失去通讯", "通讯"),
        .init("U0101", "与变速箱控制模块失去通讯", "通讯"),
        .init("U0102", "与分动箱控制模块失去通讯", "通讯"),
        .init("U0103", "与换挡控制模块失去通讯", "通讯"),
        .init("U0121", "与ABS控制模块失去通讯", "通讯"),
        .init("U0122", "与车辆动态控制模块失去通讯", "通讯"),
        .init("U0126", "与转向角传感器模块失去通讯", "通讯"),
        .init("U0129", "与制动系统控制模块失去通讯", "通讯"),
        .init("U0140", "与车身控制模块失去通讯", "通讯"),
        .init("U0151", "与气囊控制模块失去通讯", "通讯"),
        .init("U0155", "与仪表控制模块失去通讯", "通讯"),
        .init("U0164", "与空调控制模块失去通讯", "通讯"),
        .init("U0184", "与音响控制模块失去通讯", "通讯"),    ]
}

// MARK: - 故障码查询页（手动输入 / 拍诊断报告提取；可挂到维修单）

struct FaultCodeView: View {
    var onAddRecord: ((FaultRecord) -> Void)? = nil
    var onAddItem: ((String, String) -> Void)? = nil
    @Environment(\.dismiss) var dismiss
    @State var query = ""
    @State var results: [FaultInfo] = []
    @State var unknownCodes: [String] = []
    @State var suspectedCodes: [String] = []
    @State var message: String?
    @State var showCamera = false
    @State var showAlbum = false
    @State var ocrBusy = false
    @State var addedCodes: Set<String> = []

    let hotCodes = ["P0171", "P0300", "P0420", "P0442", "P0128", "P0335", "P0700", "U0100"]

    var body: some View {
        NavigationStack {
            List {
                Section {
                    HStack {
                        TextField("输入故障码，如 P0171（可多个，空格隔开）", text: $query)
                            .textInputAutocapitalization(.characters)
                            .autocorrectionDisabled()
                            .font(.system(size: 18, design: .monospaced))
                        Button("查询") { search(texts: [query]) }
                            .buttonStyle(.borderedProminent)
                            .disabled(query.trimmingCharacters(in: .whitespaces).isEmpty)
                    }
                    HStack(spacing: 16) {
                        Button { showCamera = true } label: {
                            Label("拍诊断报告提取", systemImage: "camera.fill")
                        }
                        Button { showAlbum = true } label: {
                            Label("相册选报告图", systemImage: "photo")
                        }
                        if ocrBusy { ProgressView() }
                    }
                    .font(.subheadline)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            Text("常见码").font(.caption).foregroundStyle(.secondary)
                            ForEach(hotCodes, id: \.self) { code in
                                Button(code) {
                                    query = code
                                    search(texts: [code])
                                }
                                .font(.system(size: 13, design: .monospaced))
                                .padding(.horizontal, 10).padding(.vertical, 5)
                                .background(Color.red.opacity(0.12)).cornerRadius(12)
                                .buttonStyle(.plain)
                            }
                        }
                    }
                    if let message = message {
                        Text(message).font(.caption).foregroundStyle(.orange)
                    }
                } header: {
                    SectionTitle("故障码查询（离线码库 \(FaultCatalog.all.count) 条）", .red)
                }
                .sectionTint(.red)

                ForEach(results) { info in
                    Section {
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Text(info.code).font(.system(size: 22, weight: .bold, design: .monospaced))
                                Text(info.title).font(.headline)
                            }
                            labeled("可能原因", info.causes)
                            labeled("检查顺序", info.checks)
                            labeled("相关部件", info.parts)
                            HStack(spacing: 12) {
                                if let onAddRecord = onAddRecord {
                                    Button(addedCodes.contains(info.code) ? "已记到维修单" : "记到维修单") {
                                        onAddRecord(FaultRecord(code: info.code, title: info.title))
                                        addedCodes.insert(info.code)
                                    }
                                    .buttonStyle(.borderedProminent)
                                    .disabled(addedCodes.contains(info.code))
                                }
                                if let onAddItem = onAddItem {
                                    Button("相关部件加为维修项目") {
                                        onAddItem("故障相关", info.parts)
                                        message = "已加到维修项目（价格0），回单子里改价格"
                                    }
                                    .buttonStyle(.bordered)
                                }
                            }
                            .font(.subheadline)
                        }
                        .padding(.vertical, 4)
                    }
                }

                if !unknownCodes.isEmpty || !suspectedCodes.isEmpty {
                    Section {
                        ForEach(unknownCodes + suspectedCodes, id: \.self) { code in
                            HStack {
                                Text(code).font(.system(size: 18, weight: .bold, design: .monospaced))
                                Text("离线库查不到，可能是厂家专用码")
                                    .font(.subheadline).foregroundStyle(.secondary)
                                Spacer()
                                if let onAddRecord = onAddRecord {
                                    Button(addedCodes.contains(code) ? "已记" : "先记到单子") {
                                        onAddRecord(FaultRecord(code: code, title: "厂家专用码（待确认）"))
                                        addedCodes.insert(code)
                                    }
                                    .font(.subheadline)
                                    .disabled(addedCodes.contains(code))
                                }
                            }
                        }
                        Text("厂家专用码（比如宝马134601那种）公开库不全，别乱换件。把诊断报告照片发给 Muse，几个码串起来一起分析更准。")
                            .font(.caption).foregroundStyle(.secondary)
                    } header: {
                        SectionTitle("查不到的码", .gray)
                    }
                    .sectionTint(.gray)
                }
            }
            .navigationTitle("故障码查询")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭") { dismiss() }
                }
            }
            .sheet(isPresented: $showCamera) {
                ImagePicker(sourceType: .camera, isPresented: $showCamera) { image in
                    recognize(image)
                }
            }
            .sheet(isPresented: $showAlbum) {
                ImagePicker(sourceType: .photoLibrary, isPresented: $showAlbum) { image in
                    recognize(image)
                }
            }
        }
    }

    func labeled(_ title: String, _ text: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.caption).bold().foregroundStyle(.secondary)
            Text(text).font(.subheadline)
        }
    }

    func recognize(_ image: UIImage?) {
        guard let image = image else { return }
        ocrBusy = true
        OCR.recognize(image) { lines in
            ocrBusy = false
            search(texts: lines)
            if results.isEmpty && unknownCodes.isEmpty && suspectedCodes.isEmpty {
                message = "报告里没提取到故障码，拍正拍清楚点，或手动输入"
            }
        }
    }

    func search(texts: [String]) {
        let found = FaultCatalog.extractCodes(from: texts)
        var infos: [FaultInfo] = []
        var unknown: [String] = []
        for code in found.generic {
            if let info = FaultCatalog.lookup(code) {
                infos.append(info)
            } else {
                unknown.append(code)
            }
        }
        results = infos
        unknownCodes = unknown
        suspectedCodes = found.suspected
        if found.generic.isEmpty && found.suspected.isEmpty {
            message = "没认出故障码格式。通用码长这样：P0171、B1234、C0035、U0100"
        } else {
            message = nil
        }
    }
}
