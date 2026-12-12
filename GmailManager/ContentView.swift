import SwiftUI
import UIKit

struct AccountRecord: Identifiable, Codable {
    var id = UUID()
    var email: String
    var password: String
    var phone: String
    var provider: String
    var otp: String
    var status: AccountStatus
    var note: String
    var createdAt = Date()
    var updatedAt = Date()
}

enum AccountStatus: String, Codable, CaseIterable, Identifiable {
    case planned = "Chưa bắt đầu"
    case waiting = "Chờ xác minh"
    case verified = "Đã xác minh"
    case issue = "Cần kiểm tra"
    var id: String { rawValue }
    var color: Color {
        switch self {
        case .planned: return .secondary
        case .waiting: return .orange
        case .verified: return .green
        case .issue: return .red
        }
    }
}

@MainActor
final class AccountStore: ObservableObject {
    @Published var records: [AccountRecord] = [] { didSet { save() } }
    @Published var providerName = UserDefaults.standard.string(forKey: "providerName") ?? ""
    @Published var providerWebsite = UserDefaults.standard.string(forKey: "providerWebsite") ?? ""
    @Published var providerNote = UserDefaults.standard.string(forKey: "providerNote") ?? ""
    private let storageKey = "gmail_manager_records_v2"

    init() {
        if let data = UserDefaults.standard.data(forKey: storageKey),
           let saved = try? JSONDecoder().decode([AccountRecord].self, from: data) {
            records = saved
        }
    }
    func add(_ record: AccountRecord) { records.insert(record, at: 0) }
    func update(_ record: AccountRecord) {
        guard let index = records.firstIndex(where: { $0.id == record.id }) else { return }
        var changed = record
        changed.updatedAt = Date()
        records[index] = changed
    }
    func delete(_ record: AccountRecord) { records.removeAll { $0.id == record.id } }
    func saveProvider() {
        UserDefaults.standard.set(providerName, forKey: "providerName")
        UserDefaults.standard.set(providerWebsite, forKey: "providerWebsite")
        UserDefaults.standard.set(providerNote, forKey: "providerNote")
    }
    private func save() {
        guard let data = try? JSONEncoder().encode(records) else { return }
        UserDefaults.standard.set(data, forKey: storageKey)
    }
    var csv: String {
        let rows = records.map {
            [ $0.email, $0.phone, $0.provider, $0.status.rawValue, $0.note ]
                .map { "\"" + $0.replacingOccurrences(of: "\"", with: "\"\"") + "\"" }
                .joined(separator: ",")
        }
        return (["Email,Phone,Provider,Status,Note"] + rows).joined(separator: "\n")
    }
}

struct ContentView: View {
    @StateObject private var store = AccountStore()
    @State private var selectedTab = 0
    @State private var showingAdd = false
    @State private var search = ""
    @State private var queueRunning = false
    @State private var activeQueueID: UUID?
    @State private var queueMessage = "Sẵn sàng xử lý hồ sơ theo hàng đợi."

    private var pendingQueue: [AccountRecord] {
        store.records.filter { $0.status == .planned || $0.status == .waiting }
    }

    private var activeQueueRecord: AccountRecord? {
        guard let id = activeQueueID else { return nil }
        return store.records.first { $0.id == id }
    }

    private var filtered: [AccountRecord] {
        guard !search.isEmpty else { return store.records }
        return store.records.filter {
            $0.email.localizedCaseInsensitiveContains(search) ||
            $0.phone.localizedCaseInsensitiveContains(search) ||
            $0.provider.localizedCaseInsensitiveContains(search)
        }
    }

    var body: some View {
        TabView(selection: $selectedTab) {
            dashboard.tag(0).tabItem { Label("Tổng quan", systemImage: "square.grid.2x2.fill") }
            accounts.tag(1).tabItem { Label("Tài khoản", systemImage: "person.crop.rectangle.stack") }
            SMSCenterView(store: store).tag(2).tabItem { Label("SMS / OTP", systemImage: "message.badge.filled.fill") }
            settings.tag(3).tabItem { Label("Cài đặt", systemImage: "gearshape.fill") }
        }
        .tint(.blue)
        .sheet(isPresented: $showingAdd) {
            AccountEditorView { store.add($0) }
        }
    }

    private var dashboard: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    hero
                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                        MetricCard(title: "Tổng hồ sơ", value: "\(store.records.count)", icon: "person.3.fill", tint: .blue)
                        MetricCard(title: "Đã xác minh", value: "\(store.records.filter { $0.status == .verified }.count)", icon: "checkmark.seal.fill", tint: .green)
                        MetricCard(title: "Đang chờ", value: "\(store.records.filter { $0.status == .waiting }.count)", icon: "clock.fill", tint: .orange)
                        MetricCard(title: "Cần kiểm tra", value: "\(store.records.filter { $0.status == .issue }.count)", icon: "exclamationmark.triangle.fill", tint: .red)
                    }
                    queuePanel
                    HStack {
                        Text("Thao tác nhanh").font(.headline)
                        Spacer()
                    }
                    HStack(spacing: 12) {
                        QuickAction(title: "Thêm hồ sơ", icon: "plus.circle.fill") { showingAdd = true }
                        QuickAction(title: "Mở Gmail", icon: "envelope.fill") { openGmail() }
                        QuickAction(title: "Trung tâm OTP", icon: "message.fill") { selectedTab = 2 }
                    }
                    VStack(alignment: .leading, spacing: 8) {
                        Label("Lưu ý bảo mật", systemImage: "lock.shield.fill").font(.headline)
                        Text("Ứng dụng lưu hồ sơ trên thiết bị. Không gửi mật khẩu hoặc mã xác minh cho người khác. Việc đăng ký và xác minh phải tuân thủ quy định của Google và nhà cung cấp số.")
                            .font(.subheadline).foregroundStyle(.secondary)
                    }
                    .padding(16).frame(maxWidth: .infinity, alignment: .leading)
                    .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 18))
                }
                .padding(16).frame(maxWidth: 720).frame(maxWidth: .infinity)
            }
            .background(Color(uiColor: .systemGroupedBackground))
            .navigationTitle("GMAIL MANAGER")
        }
    }

    private var queuePanel: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("HÀNG ĐỢI HỒ SƠ", systemImage: "arrow.trianglehead.2.clockwise")
                    .font(.headline)
                Spacer()
                Text(queueRunning ? "ĐANG CHẠY" : "ĐANG DỪNG")
                    .font(.caption2.bold())
                    .foregroundStyle(queueRunning ? .green : .secondary)
                    .padding(.horizontal, 9).padding(.vertical, 5)
                    .background((queueRunning ? Color.green : Color.secondary).opacity(0.12), in: Capsule())
            }
            Text(queueMessage).font(.subheadline).foregroundStyle(.secondary)
            if let record = activeQueueRecord {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Hồ sơ hiện tại").font(.caption).foregroundStyle(.secondary)
                    Text(record.email).font(.headline).lineLimit(1)
                    Text("Trạng thái: \(record.status.rawValue)")
                        .font(.caption).foregroundStyle(record.status.color)
                }
                .padding(12).frame(maxWidth: .infinity, alignment: .leading)
                .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 12))
            }
            Button(action: createOneGmailDraft) {
                Label("TẠO 1 GMAIL", systemImage: "wand.and.stars")
                    .font(.headline.bold()).frame(maxWidth: .infinity).padding(.vertical, 15)
            }
            .buttonStyle(.borderedProminent)
            .disabled(queueRunning)
            Text("Một lần bấm chỉ tạo một hồ sơ nháp, sinh tên gợi ý và mật khẩu, sau đó mở trang đăng ký Google. Bạn tự thực hiện bước gửi đăng ký và xác minh.")
                .font(.caption2).foregroundStyle(.secondary)
            HStack(spacing: 10) {
                Button(action: startQueue) {
                    Label("TIẾP TỤC HỒ SƠ", systemImage: "play.fill")
                        .font(.subheadline.bold()).frame(maxWidth: .infinity).padding(.vertical, 13)
                }
                .buttonStyle(.bordered)
                .disabled(queueRunning || pendingQueue.isEmpty)
                Button(action: stopQueue) {
                    Label("DỪNG", systemImage: "stop.fill")
                        .font(.subheadline.bold()).frame(maxWidth: .infinity).padding(.vertical, 13)
                }
                .buttonStyle(.bordered)
                .disabled(!queueRunning)
            }
            if queueRunning {
                Button(action: completeCurrentAndContinue) {
                    Label("Đã hoàn tất bước này – hồ sơ tiếp theo", systemImage: "checkmark.circle.fill")
                        .font(.subheadline.weight(.semibold)).frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .tint(.green)
            }
            HStack {
                Label("\(pendingQueue.count) hồ sơ đang chờ", systemImage: "list.number")
                Spacer()
                Text("\(store.records.filter { $0.status == .verified }.count) hoàn tất")
            }
            .font(.caption).foregroundStyle(.secondary)
            Text("Ứng dụng chỉ chuẩn bị hồ sơ và mở trang Google. Bạn tự gửi biểu mẫu, nhập OTP và xử lý CAPTCHA hoặc yêu cầu bảo mật. Nếu gặp lỗi, đổi trạng thái hồ sơ thành Cần kiểm tra.")
                .font(.caption2).foregroundStyle(.secondary)
        }
        .padding(16)
        .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 18))
    }

    private func createOneGmailDraft() {
        guard !queueRunning else { return }
        let suffix = String(UUID().uuidString.replacingOccurrences(of: "-", with: "").prefix(7).lowercased())
        let suggestedEmail = "gmail.user\(suffix)@gmail.com"
        let rawPassword = UUID().uuidString.replacingOccurrences(of: "-", with: "")
        let generatedPassword = "Gm!\(rawPassword.prefix(17))9#"
        let draft = AccountRecord(
            email: suggestedEmail,
            password: generatedPassword,
            phone: "",
            provider: "Chưa chọn số SMS",
            otp: "",
            status: .waiting,
            note: "Hồ sơ được tạo bằng nút TẠO 1 GMAIL. Email là tên gợi ý, chưa được Google cấp. Mở trang đăng ký và tự hoàn tất các bước xác minh."
        )
        store.add(draft)
        queueRunning = true
        activeQueueID = draft.id
        queueMessage = "Đã tạo một hồ sơ nháp. Tên đăng nhập chỉ là gợi ý; hãy kiểm tra khả dụng trên Google và tự hoàn tất xác minh."
        openGoogleSignup()
    }

    private func startQueue() {
        guard !queueRunning else { return }
        let next = store.records.first { $0.status == .waiting } ?? store.records.first { $0.status == .planned }
        guard let record = next else {
            queueMessage = "Không còn hồ sơ trong hàng đợi."
            return
        }
        queueRunning = true
        activeQueueID = record.id
        if record.status == .planned {
            var updated = record
            updated.status = .waiting
            store.update(updated)
        }
        queueMessage = "Đang xử lý hồ sơ đầu tiên. Hãy hoàn tất các bước trên trang Google."
        openGoogleSignup()
    }

    private func stopQueue() {
        queueRunning = false
        queueMessage = "Đã dừng hàng đợi. Hồ sơ hiện tại được giữ nguyên để tiếp tục sau."
    }

    private func completeCurrentAndContinue() {
        guard queueRunning, let id = activeQueueID,
              let current = store.records.first(where: { $0.id == id }) else { return }
        var completed = current
        completed.status = .verified
        store.update(completed)

        let next = store.records.first { $0.status == .planned }
        guard let next else {
            queueRunning = false
            activeQueueID = nil
            queueMessage = "Đã xử lý hết hàng đợi."
            return
        }
        var waiting = next
        waiting.status = .waiting
        store.update(waiting)
        activeQueueID = waiting.id
        queueMessage = "Đã ghi nhận hồ sơ trước. Đang chuyển sang hồ sơ tiếp theo."
        openGoogleSignup()
    }

    private func openGoogleSignup() {
        guard let url = URL(string: "https://accounts.google.com/signup") else { return }
        UIApplication.shared.open(url)
    }

    private var hero: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Image(systemName: "envelope.badge.shield.half.filled").font(.system(size: 28))
                Spacer()
                Text("PERSONAL TOOL").font(.caption2.bold()).tracking(1.2)
                    .padding(.horizontal, 10).padding(.vertical, 6)
                    .background(.white.opacity(0.16), in: Capsule())
            }
            Text("Quản lý mọi thứ\\ntrong một nơi").font(.system(size: 28, weight: .bold, design: .rounded))
            Text("Hồ sơ • Trạng thái • Số điện thoại • OTP").font(.subheadline).opacity(0.9)
        }
        .foregroundStyle(.white).padding(22).frame(maxWidth: .infinity, alignment: .leading)
        .background(LinearGradient(colors: [Color(red: 0.08, green: 0.30, blue: 0.72), Color(red: 0.12, green: 0.58, blue: 0.91)], startPoint: .topLeading, endPoint: .bottomTrailing), in: RoundedRectangle(cornerRadius: 24))
    }

    private var accounts: some View {
        NavigationStack {
            List {
                if filtered.isEmpty {
                    VStack(spacing: 10) { Image(systemName: "tray").font(.largeTitle).foregroundStyle(.secondary); Text("Chưa có hồ sơ").font(.headline); Text("Nhấn dấu + để thêm hồ sơ tài khoản.").font(.subheadline).foregroundStyle(.secondary) }.frame(maxWidth: .infinity).padding(.vertical, 40)
                } else {
                    ForEach(filtered) { record in
                        NavigationLink {
                            AccountDetailView(record: record) { store.update($0) } onDelete: { store.delete(record) }
                        } label: {
                            HStack(spacing: 12) {
                                Image(systemName: "envelope.fill").foregroundStyle(.blue)
                                    .frame(width: 42, height: 42).background(.blue.opacity(0.1), in: RoundedRectangle(cornerRadius: 12))
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(record.email).font(.headline).lineLimit(1)
                                    Text(record.phone.isEmpty ? "Chưa có số điện thoại" : record.phone).font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer()
                                Text(record.status.rawValue).font(.caption2.bold()).foregroundStyle(record.status.color)
                            }.padding(.vertical, 4)
                        }
                    }.onDelete { offsets in
                        let ids = offsets.map { filtered[$0].id }
                        store.records.removeAll { ids.contains($0.id) }
                    }
                }
            }
            .searchable(text: $search, prompt: "Tìm email, số điện thoại...")
            .navigationTitle("Tài khoản")
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) { Button { showingAdd = true } label: { Image(systemName: "plus") } }
                ToolbarItem(placement: .navigationBarLeading) {
                    ShareLink(item: store.csv) { Image(systemName: "square.and.arrow.up") }
                        .disabled(store.records.isEmpty)
                }
            }
        }
    }

    private var settings: some View {
        NavigationStack {
            Form {
                Section("Nhà cung cấp SMS") {
                    TextField("Tên nhà cung cấp", text: $store.providerName)
                    TextField("Website / trang API", text: $store.providerWebsite)
                        .textInputAutocapitalization(.never).keyboardType(.URL)
                    TextField("Ghi chú tích hợp", text: $store.providerNote, axis: .vertical).lineLimit(2...5)
                    Button("Lưu cấu hình") { store.saveProvider() }
                }
                Section("Tích hợp thực tế") {
                    Label("Chưa kết nối API nhận SMS", systemImage: "info.circle.fill").foregroundStyle(.orange)
                    Text("Mỗi nhà cung cấp có API, cách xác thực và định dạng tin nhắn khác nhau. Cần tài liệu API chính thức và tài khoản được cấp quyền để hoàn tất kết nối nhận OTP tự động.")
                        .font(.footnote).foregroundStyle(.secondary)
                    if !store.providerWebsite.isEmpty, let url = URL(string: store.providerWebsite), ["https", "http"].contains(url.scheme?.lowercased() ?? "") {
                        Link("Mở website nhà cung cấp", destination: url)
                    }
                }
                Section("Ứng dụng") {
                    LabeledContent("Phiên bản", value: "1.0")
                    LabeledContent("Lưu trữ", value: "Trên thiết bị")
                    Button(action: openGmail) { Label("Mở Gmail", systemImage: "envelope") }
                    Button("Xóa toàn bộ hồ sơ", role: .destructive) { store.records = [] }
                }
            }
            .navigationTitle("Cài đặt")
        }
    }

    private func openGmail() {
        guard let url = URL(string: "https://accounts.google.com/") else { return }
        UIApplication.shared.open(url)
    }
}

struct MetricCard: View {
    let title: String; let value: String; let icon: String; let tint: Color
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Image(systemName: icon).font(.title3).foregroundStyle(tint)
            Text(value).font(.system(size: 27, weight: .bold, design: .rounded))
            Text(title).font(.caption).foregroundStyle(.secondary)
        }.frame(maxWidth: .infinity, alignment: .leading).padding(15)
            .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 17))
    }
}

struct QuickAction: View {
    let title: String; let icon: String; let action: () -> Void
    var body: some View {
        Button(action: action) {
            VStack(spacing: 8) {
                Image(systemName: icon).font(.title2)
                Text(title).font(.caption.weight(.semibold)).multilineTextAlignment(.center)
            }.frame(maxWidth: .infinity).padding(.vertical, 14)
                .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 15))
        }.buttonStyle(.plain)
    }
}

struct AccountEditorView: View {
    var onSave: (AccountRecord) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var email = ""
    @State private var password = ""
    @State private var phone = ""
    @State private var provider = ""
    @State private var otp = ""
    @State private var status: AccountStatus = .planned
    @State private var note = ""

    private static func makeStrongPassword() -> String {
        let raw = UUID().uuidString.replacingOccurrences(of: "-", with: "")
        return "Gm!" + String(raw.prefix(17)) + "9#"
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Thông tin đăng nhập") {
                    TextField("Email / tên tài khoản", text: $email).textInputAutocapitalization(.never).keyboardType(.emailAddress).autocorrectionDisabled()
                    SecureField("Mật khẩu (nếu cần lưu)", text: $password)
                    HStack {
                        Button {
                            password = Self.makeStrongPassword()
                        } label: {
                            Label("Tạo mật khẩu ngẫu nhiên", systemImage: "key.fill")
                        }
                        Spacer()
                        if !password.isEmpty {
                            Button("Sao chép") { UIPasteboard.general.string = password }
                        }
                    }
                    Text("Bạn có thể tự nhập hoặc tạo mật khẩu ngẫu nhiên. Hãy lưu lại ở nơi an toàn; bản hiện tại lưu dữ liệu trên thiết bị.")
                        .font(.caption).foregroundStyle(.secondary)
                        .font(.caption).foregroundStyle(.secondary)
                }
                Section("Thông tin xác minh") {
                    TextField("Số điện thoại", text: $phone).keyboardType(.phonePad)
                    TextField("Nhà cung cấp số", text: $provider)
                    TextField("OTP (nhập thủ công)", text: $otp).keyboardType(.numberPad)
                    Picker("Trạng thái", selection: $status) {
                        ForEach(AccountStatus.allCases) { Text($0.rawValue).tag($0) }
                    }
                }
                Section("Ghi chú") { TextField("Ghi chú thêm", text: $note, axis: .vertical).lineLimit(2...5) }
                Section {
                    Button("Tạo hồ sơ") {
                        onSave(AccountRecord(email: email.trimmingCharacters(in: .whitespacesAndNewlines), password: password, phone: phone, provider: provider, otp: otp, status: status, note: note))
                        dismiss()
                    }.disabled(email.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .navigationTitle("Thêm tài khoản")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Hủy") { dismiss() } } }
        }
    }
}

struct AccountDetailView: View {
    @State var record: AccountRecord
    var onUpdate: (AccountRecord) -> Void
    var onDelete: () -> Void
    @State private var editing = false
    @State private var revealPassword = false

    var body: some View {
        Form {
            Section("Tài khoản") {
                CopyValueRow(title: "Email", value: record.email)
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Mật khẩu").font(.caption).foregroundStyle(.secondary)
                        Text(revealPassword ? record.password : String(repeating: "•", count: min(record.password.count, 16)))
                    }
                    Spacer()
                    Button(revealPassword ? "Ẩn" : "Hiện") { revealPassword.toggle() }
                    Button { UIPasteboard.general.string = record.password } label: { Image(systemName: "doc.on.doc") }.disabled(record.password.isEmpty)
                }
            }
            Section("Số điện thoại và OTP") {
                CopyValueRow(title: "Số điện thoại", value: record.phone)
                CopyValueRow(title: "Nhà cung cấp", value: record.provider)
                CopyValueRow(title: "OTP", value: record.otp)
                Picker("Trạng thái", selection: $record.status) {
                    ForEach(AccountStatus.allCases) { Text($0.rawValue).tag($0) }
                }.onChange(of: record.status) { _ in onUpdate(record) }
            }
            Section("Ghi chú") { TextField("Ghi chú", text: $record.note, axis: .vertical).onChange(of: record.note) { _ in onUpdate(record) } }
            Section {
                Button("Chỉnh sửa hồ sơ") { editing = true }
                Button("Xóa hồ sơ", role: .destructive, action: onDelete)
            }
        }
        .navigationTitle("Chi tiết hồ sơ")
        .sheet(isPresented: $editing) {
            AccountEditExistingView(record: record) { record = $0; onUpdate($0) }
        }
    }
}

struct AccountEditExistingView: View {
    @Environment(\.dismiss) private var dismiss
    @State var record: AccountRecord
    var onSave: (AccountRecord) -> Void
    var body: some View {
        NavigationStack {
            Form {
                TextField("Email", text: $record.email).textInputAutocapitalization(.never)
                SecureField("Mật khẩu", text: $record.password)
                TextField("Số điện thoại", text: $record.phone)
                TextField("Nhà cung cấp", text: $record.provider)
                TextField("OTP", text: $record.otp)
                Picker("Trạng thái", selection: $record.status) { ForEach(AccountStatus.allCases) { Text($0.rawValue).tag($0) } }
                TextField("Ghi chú", text: $record.note, axis: .vertical)
            }
            .navigationTitle("Chỉnh sửa")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Hủy") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Lưu") { onSave(record); dismiss() } }
            }
        }
    }
}

struct CopyValueRow: View {
    let title: String; let value: String
    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.caption).foregroundStyle(.secondary)
                Text(value.isEmpty ? "Chưa nhập" : value).textSelection(.enabled)
            }
            Spacer()
            Button { UIPasteboard.general.string = value } label: { Image(systemName: "doc.on.doc") }.disabled(value.isEmpty)
        }
    }
}

struct FreeSMSCountry: Decodable, Identifiable {
    let country: Int
    let country_text: String
    var id: Int { country }
}

struct FreeSMSNumber: Decodable, Identifiable {
    let full_number: String
    let data_humans: String?
    var id: String { full_number }
}

struct FreeSMSMessage: Decodable, Identifiable {
    let id: Int
    let text: String
    let code: String?
    let created_at: String?
}

struct FreeSMSInboxResponse: Decodable {
    let countries: [FreeSMSCountry]?
    let numbers: [String: FreeSMSNumber]?
    let messages: FreeSMSMessagePage?
}

struct FreeSMSMessagePage: Decodable {
    let data: [FreeSMSMessage]?
    let number: String?
}

struct SMSCenterView: View {
    @ObservedObject var store: AccountStore
    @State private var phone = ""
    @State private var provider = ""
    @State private var otp = ""
    @State private var message = ""
    @State private var selectedAccount: UUID?
    @State private var showNotice = false
    @State private var demoSessionActive = false
    @State private var demoSMSReceived = false
    @State private var demoCode = ""
    @State private var demoMessage = "Chưa có tin nhắn thử nghiệm."
    @State private var freeCountries: [FreeSMSCountry] = []
    @State private var freeNumbers: [FreeSMSNumber] = []
    @State private var selectedCountryCode = 44
    @State private var selectedFreeNumber = ""
    @State private var freeMessages: [FreeSMSMessage] = []
    @State private var freeSMSStatus = "Chưa tải danh sách số công khai."
    @State private var freeSMSLoading = false


    @MainActor
    private func loadFreeNumbers() async {
        guard !freeSMSLoading else { return }
        freeSMSLoading = true
        defer { freeSMSLoading = false }
        var components = URLComponents(string: "https://onlinesim.io/api/getFreeList")!
        components.queryItems = [
            URLQueryItem(name: "country", value: String(selectedCountryCode)),
            URLQueryItem(name: "lang", value: "en")
        ]
        do {
            let (data, response) = try await URLSession.shared.data(from: components.url!)
            guard (response as? HTTPURLResponse)?.statusCode == 200 else {
                freeSMSStatus = "Máy chủ SMS trả về lỗi."
                return
            }
            let result = try JSONDecoder().decode(FreeSMSInboxResponse.self, from: data)
            freeCountries = result.countries ?? []
            freeNumbers = (result.numbers ?? [:]).values.sorted { $0.full_number < $1.full_number }
            if let first = freeNumbers.first, selectedFreeNumber.isEmpty || !freeNumbers.contains(where: { $0.full_number == selectedFreeNumber }) {
                selectedFreeNumber = first.full_number
                freeMessages = result.messages?.data ?? []
            }
            freeSMSStatus = freeNumbers.isEmpty ? "Hiện không có số miễn phí ở quốc gia này." : "Đã tải \(freeNumbers.count) số công khai."
        } catch {
            freeSMSStatus = "Không tải được dữ liệu: \(error.localizedDescription)"
        }
    }

    @MainActor
    private func loadFreeMessages() async {
        guard !freeSMSLoading, !selectedFreeNumber.isEmpty else { return }
        freeSMSLoading = true
        defer { freeSMSLoading = false }
        var components = URLComponents(string: "https://onlinesim.io/api/getFreeList")!
        components.queryItems = [
            URLQueryItem(name: "country", value: String(selectedCountryCode)),
            URLQueryItem(name: "number", value: selectedFreeNumber),
            URLQueryItem(name: "lang", value: "en")
        ]
        do {
            let (data, response) = try await URLSession.shared.data(from: components.url!)
            guard (response as? HTTPURLResponse)?.statusCode == 200 else {
                freeSMSStatus = "Không tải được hộp thư SMS."
                return
            }
            let result = try JSONDecoder().decode(FreeSMSInboxResponse.self, from: data)
            freeMessages = result.messages?.data ?? []
            freeSMSStatus = "Đã cập nhật hộp thư của \(selectedFreeNumber)."
        } catch {
            freeSMSStatus = "Lỗi tải SMS: \(error.localizedDescription)"
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Label("CHẾ ĐỘ SMS THỬ NGHIỆM", systemImage: "testtube.2")
                                .font(.caption.bold())
                            Spacer()
                            Text("MIỄN PHÍ")
                                .font(.caption2.bold())
                                .foregroundStyle(.green)
                                .padding(.horizontal, 8).padding(.vertical, 4)
                                .background(.green.opacity(0.12), in: Capsule())
                        }
                        Text("Kiểm tra giao diện nhận SMS mà không cần mua số hoặc API Key.")
                            .font(.subheadline)
                        Text("Đây chỉ là mô phỏng. Không có số điện thoại thật, không gửi hoặc nhận SMS từ mạng di động và không dùng mã thử nghiệm để xác minh Google.")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 4)
                }

                Section("Phiên số thử nghiệm") {
                    if demoSessionActive {
                        LabeledContent("Số thử nghiệm", value: "DEMO-SIM-001")
                        LabeledContent("Nhà cung cấp", value: "SMS Demo")
                        LabeledContent("Trạng thái", value: demoSMSReceived ? "Đã có SMS mô phỏng" : "Đang chờ SMS mô phỏng")
                            .foregroundStyle(demoSMSReceived ? .green : .orange)
                        if demoSMSReceived {
                            VStack(alignment: .leading, spacing: 6) {
                                Text("Tin nhắn thử nghiệm").font(.caption).foregroundStyle(.secondary)
                                Text(demoMessage).font(.subheadline)
                                HStack {
                                    Text("Mã OTP DEMO").font(.caption).foregroundStyle(.secondary)
                                    Spacer()
                                    Text(demoCode).font(.title2.bold().monospacedDigit())
                                    Button {
                                        UIPasteboard.general.string = demoCode
                                    } label: {
                                        Image(systemName: "doc.on.doc")
                                    }
                                }
                            }
                            .padding(12)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 12))
                        }
                        Button {
                            demoSMSReceived = true
                            demoCode = "123456"
                            demoMessage = "SMS DEMO: Mã kiểm tra giao diện của bạn là 123456. Đây không phải OTP thật."
                        } label: {
                            Label("Làm mới SMS thử nghiệm", systemImage: "arrow.clockwise")
                        }
                        Button(role: .destructive) {
                            demoSessionActive = false
                            demoSMSReceived = false
                            demoCode = ""
                            demoMessage = "Chưa có tin nhắn thử nghiệm."
                        } label: {
                            Label("Hủy số thử nghiệm", systemImage: "xmark.circle")
                        }
                    } else {
                        Text("Chưa có phiên thử nghiệm. Nhấn nút bên dưới để tạo phiên mô phỏng.")
                            .font(.subheadline).foregroundStyle(.secondary)
                        Button {
                            demoSessionActive = true
                            demoSMSReceived = false
                            demoCode = ""
                            demoMessage = "Chưa có tin nhắn thử nghiệm."
                        } label: {
                            Label("Lấy số thử nghiệm miễn phí", systemImage: "plus.circle.fill")
                                .font(.headline)
                        }
                        .buttonStyle(.borderedProminent)
                    }
                }

                Section("Hộp thư SMS công khai miễn phí") {
                    Text("Số dùng chung từ OnlineSim. Tin nhắn công khai có thể được mọi người xem; dịch vụ đích có thể từ chối số. Chỉ dùng để thử nghiệm ứng dụng của bạn, không dùng cho tài khoản cá nhân hoặc thông tin nhạy cảm.")
                        .font(.caption).foregroundStyle(.secondary)
                    if !freeCountries.isEmpty {
                        Picker("Quốc gia", selection: $selectedCountryCode) {
                            ForEach(freeCountries) { country in
                                Text("\(country.country_text) (+\(country.country))").tag(country.country)
                            }
                        }
                        .onChange(of: selectedCountryCode) { _ in
                            Task { await loadFreeNumbers() }
                        }
                    }
                    if !freeNumbers.isEmpty {
                        Picker("Số công khai", selection: $selectedFreeNumber) {
                            ForEach(freeNumbers) { number in
                                Text(number.full_number).tag(number.full_number)
                            }
                        }
                        .onChange(of: selectedFreeNumber) { _ in
                            Task { await loadFreeMessages() }
                        }
                    }
                    Text(freeSMSStatus).font(.caption).foregroundStyle(.secondary)
                    HStack {
                        Button {
                            Task { await loadFreeNumbers() }
                        } label: {
                            Label("Tải số miễn phí", systemImage: "phone.badge.plus")
                        }
                        .disabled(freeSMSLoading)
                        Spacer()
                        Button {
                            Task { await loadFreeMessages() }
                        } label: {
                            Label("Làm mới SMS", systemImage: "arrow.clockwise")
                        }
                        .disabled(freeSMSLoading || selectedFreeNumber.isEmpty)
                    }
                    if !freeMessages.isEmpty {
                        ForEach(freeMessages) { sms in
                            VStack(alignment: .leading, spacing: 5) {
                                Text(sms.text).font(.subheadline)
                                HStack {
                                    if let code = sms.code, !code.isEmpty {
                                        Text("Mã: \(code)").font(.headline.monospacedDigit())
                                    }
                                    Spacer()
                                    if let date = sms.created_at {
                                        Text(date).font(.caption2).foregroundStyle(.secondary)
                                    }
                                }
                            }
                            .padding(.vertical, 4)
                        }
                    } else {
                        Text("Chưa có tin nhắn công khai cho số đã chọn.")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    Link("Mở OnlineSim", destination: URL(string: "https://onlinesim.io/")!)
                }

                Section("Lưu OTP bạn tự nhận được") {
                    Picker("Gắn với tài khoản", selection: $selectedAccount) {
                        Text("Không chọn").tag(Optional<UUID>.none)
                        ForEach(store.records) { record in
                            Text(record.email).tag(Optional(record.id))
                        }
                    }
                    TextField("Số điện thoại thật (nếu có)", text: $phone).keyboardType(.phonePad)
                    TextField("Nhà cung cấp", text: $provider)
                    TextField("Mã OTP", text: $otp).keyboardType(.numberPad)
                    TextField("Nội dung SMS (tùy chọn)", text: $message, axis: .vertical).lineLimit(2...4)
                    Button("Lưu OTP vào hồ sơ") {
                        guard let id = selectedAccount,
                              var record = store.records.first(where: { $0.id == id }) else {
                            showNotice = true
                            return
                        }
                        record.phone = phone
                        record.provider = provider
                        record.otp = otp
                        record.status = .waiting
                        record.note = message.isEmpty ? record.note : message
                        store.update(record)
                        otp = ""
                        message = ""
                    }
                    .disabled(otp.trimmingCharacters(in: .whitespaces).isEmpty)
                }

                Section("Kết nối API thật") {
                    Label("Chưa kết nối nhà cung cấp SMS", systemImage: "wifi.slash")
                        .foregroundStyle(.orange)
                    Text("Để nhận tin nhắn thật, cần có nhà cung cấp, tài khoản và tài liệu API chính thức. API Key sẽ được lưu ở máy chủ, không nhúng trực tiếp vào IPA.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            }
            .navigationTitle("SMS & OTP")
            .alert("Chọn tài khoản trước", isPresented: $showNotice) {
                Button("Đã hiểu", role: .cancel) {}
            } message: {
                Text("Hãy chọn hồ sơ muốn lưu mã OTP.")
            }
        }
    }
}
