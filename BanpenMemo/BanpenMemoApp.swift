import SwiftUI

@main
struct BanpenMemoApp: App {
    var body: some Scene {
        WindowGroup { ContentView() }
    }
}

struct RepairItem: Codable, Identifiable {
    var id = UUID()
    var part: String = ""
    var name: String = ""
    var price: Double = 0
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
    var paid: Bool = false
    var items: [RepairItem] = []
    var total: Double { items.reduce(0) { $0 + $1.price } }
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
}

struct ContentView: View {
    @StateObject var store = Store()
    @State var query = ""
    @State var editing: Repair?
    @State var showNew = false

    var filtered: [Repair] {
        let q = query.trimmingCharacters(in: .whitespaces).uppercased()
        let list = store.repairs.sorted { $0.date > $1.date }
        return q.isEmpty ? list : list.filter {
            $0.plate.uppercased().contains(q) || $0.customer.contains(query) || $0.phone.contains(query)
        }
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    HStack {
                        stat("在修", store.repairs.filter { $0.status == "维修中" }.count)
                        stat("待交车", store.repairs.filter { $0.status == "已完工" }.count)
                        stat("未收款", store.repairs.filter { !$0.paid }.count)
                    }
                }
                ForEach(filtered) { r in
                    Button { editing = r } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text(r.plate).font(.headline)
                                Text(r.model).foregroundStyle(.secondary)
                                Spacer()
                                Text("¥\(Int(r.total))").font(.headline)
                            }
                            HStack {
                                Text(r.status).font(.caption)
                                    .padding(.horizontal, 6).padding(.vertical, 2)
                                    .background(Color.blue.opacity(0.15)).cornerRadius(4)
                                Text(r.paid ? "已收款" : "未收款").font(.caption)
                                    .foregroundStyle(r.paid ? .green : .red)
                                Text(r.customer).font(.caption).foregroundStyle(.secondary)
                                Spacer()
                                Text(r.date, style: .date).font(.caption).foregroundStyle(.secondary)
                            }
                            Text(r.items.map { "\($0.part)\($0.name)" }.joined(separator: "、"))
                                .font(.caption).foregroundStyle(.secondary).lineLimit(1)
                        }
                    }.buttonStyle(.plain)
                }
                .onDelete { idx in
                    let ids = idx.map { filtered[$0].id }
                    store.repairs.removeAll { ids.contains($0.id) }
                }
            }
            .navigationTitle("钣喷维修备忘录")
            .searchable(text: $query, prompt: "输入车牌号搜索")
            .toolbar {
                Button { showNew = true } label: { Image(systemName: "plus") }
            }
            .sheet(isPresented: $showNew) {
                EditView(repair: Repair()) { store.repairs.append($0) }
            }
            .sheet(item: $editing) { r in
                EditView(repair: r) { updated in
                    if let i = store.repairs.firstIndex(where: { $0.id == updated.id }) {
                        store.repairs[i] = updated
                    }
                }
            }
        }
    }

    func stat(_ label: String, _ value: Int) -> some View {
        VStack { Text("\(value)").font(.title2).bold(); Text(label).font(.caption).foregroundStyle(.secondary) }
            .frame(maxWidth: .infinity)
    }
}

struct EditView: View {
    @Environment(\.dismiss) var dismiss
    @State var repair: Repair
    var onSave: (Repair) -> Void
    let statuses = ["待修", "维修中", "已完工", "已交车"]

    var body: some View {
        NavigationStack {
            Form {
                Section("车辆信息") {
                    TextField("车牌号", text: $repair.plate)
                    TextField("车型", text: $repair.model)
                    TextField("公里数", text: $repair.mileage).keyboardType(.numberPad)
                    DatePicker("进厂日期", selection: $repair.date, displayedComponents: .date)
                }
                Section("客户") {
                    TextField("姓名", text: $repair.customer)
                    TextField("电话", text: $repair.phone).keyboardType(.phonePad)
                }
                Section("维修项目") {
                    ForEach($repair.items) { $item in
                        HStack {
                            TextField("部位", text: $item.part)
                            TextField("项目", text: $item.name)
                            TextField("价格", value: $item.price, format: .number)
                                .keyboardType(.decimalPad).frame(width: 80)
                        }
                    }
                    .onDelete { repair.items.remove(atOffsets: $0) }
                    Button("添加项目") { repair.items.append(RepairItem()) }
                    HStack { Text("合计"); Spacer(); Text("¥\(Int(repair.total))").bold() }
                }
                Section("状态") {
                    Picker("状态", selection: $repair.status) {
                        ForEach(statuses, id: \.self) { Text($0) }
                    }
                    Toggle("已收款", isOn: $repair.paid)
                }
            }
            .navigationTitle(repair.plate.isEmpty ? "新建维修单" : repair.plate)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") { onSave(repair); dismiss() }
                        .disabled(repair.plate.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
    }
}
