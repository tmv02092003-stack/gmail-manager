import SwiftUI
import UIKit

struct AccountRecord: Identifiable, Codable {
    var id = UUID()
    var username: String
    var password: String
    var phone: String
    var provider: String
    var otp: String
    var status: String
    var createdAt = Date()
}

@MainActor
final class AccountStore: ObservableObject {
    @Published var records: [AccountRecord] = [] {
        didSet { save() }
    }
    private let key = "gmail_manager_records"

    init() {
        guard let data = UserDefaults.standard.data(forKey: key),
              let decoded = try? JSONDecoder().decode([AccountRecord].self, from: data) else { return }
        records = decoded
    }

    func add(_ record: AccountRecord) { records.insert(record, at: 0) }
    func remove(at offsets: IndexSet) { records.remove(atOffsets: offsets) }

    private func save() {
        guard let data = try? JSONEncoder().encode(records) else { return }
        UserDefaults.standard.set(data, forKey: key)
    }
}

struct ContentView: View {
    @StateObject private var store = AccountStore()
    @State private var username = ""
    @State private var password = ""
    @State private var phone = ""
    @State private var provider = ""
    @State private var otp = ""
    @State private var status = "Đang chuẩn bị"
    @State private var showingForm = false
    @State private var copied = false

    private let statuses = ["Đang chuẩn bị", "Chờ xác minh", "Hoàn tất"]

    var body: some View {
        NavigationStack {
            List {
                Section {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("GMAIL MANAGER")
                            .font(.largeTitle.bold())
                        Text("Chuẩn bị và quản lý thông tin đăng ký Gmail của bạn.")
                            .foregroundStyle(.secondary)
                        Label("Đăng ký và xác minh được thực hiện thủ công trên Google.", systemImage: "hand.raised")
                            .font(.footnote)
                            .foregroundStyle(.orange)
                    }
                    .padding(.vertical, 8)
                }

                Section {
                    Button {
                        generateDetails()
                        showingForm = true
                    } label: {
                        Label("Tạo thông tin mới", systemImage: "plus.circle.fill")
                            .font(.headline)
                    }
                    .listRow 최소Height(48)
                }

                Section("Danh sách đã lưu") {
                    if store.records.isEmpty {
                        VStack(spacing: 10) {
                            Image(systemName: "person.crop.circle.badge.plus")
                                .font(.largeTitle)
                                .foregroundStyle(.secondary)
                            Text("Chưa có thông tin").font(.headline)
                            Text("Nhấn Tạo thông tin mới để bắt đầu.")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 24)
                    } else {
                        ForEach(store.records) { record in
                            NavigationLink {
                                RecordDetailView(record: record)
                            } label: {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(record.username).font(.headline)
                                    Text(record.status).font(.caption).foregroundStyle(.secondary)
                                }
                            }
                        }
                        .onDelete(perform: store.remove)
                    }
                }
            }
            .navigationTitle("Trang chủ")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                EditButton()
            }
            .sheet(isPresented: $showingForm) {
                NavigationStack {
                    Form {
                        Section("Thông tin tài khoản") {
                            TextField("Tên người dùng / email", text: $username)
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                            SecureField("Mật khẩu gợi ý", text: $password)
                            Button("Tạo tên và mật khẩu gợi ý") { generateDetails() }
                        }
                        Section("Xác minh (nhập thủ công)") {
                            TextField("Số điện thoại", text: $phone)
                                .keyboardType(.phonePad)
                            TextField("Nhà cung cấp số (nếu có)", text: $provider)
                            TextField("Mã OTP nhận được", text: $otp)
                                .keyboardType(.numberPad)
                            Picker("Trạng thái", selection: $status) {
                                ForEach(statuses, id: \.self) { Text($0) }
                            }
                        }
                        Section {
                            Button {
                                store.add(AccountRecord(username: username, password: password,
                                                        phone: phone, provider: provider, otp: otp, status: status))
                                showingForm = false
                            } label: {
                                Text("Lưu thông tin").frame(maxWidth: .infinity)
                            }
                            .disabled(username.trimmingCharacters(in: .whitespaces).isEmpty || password.isEmpty)
                        }
                    }
                    .navigationTitle("Thông tin mới")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("Đóng") { showingForm = false }
                        }
                    }
                }
            }
        }
    }

    private func generateDetails() {
        let words = ["sky", "river", "maple", "bright", "cloud", "stone", "ocean", "mint"]
        username = "\(words.randomElement()!)\(words.randomElement()!)\(Int.random(in: 100...9999))"
        let alphabet = Array("ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz23456789!@#$%")
        password = String((0..<18).compactMap { _ in alphabet.randomElement() })
    }
}

struct RecordDetailView: View {
    let record: AccountRecord

    var body: some View {
        Form {
            Section("Tài khoản") {
                CopyRow(title: "Tên người dùng", value: record.username)
                CopyRow(title: "Mật khẩu", value: record.password, sensitive: true)
            }
            Section("Xác minh") {
                CopyRow(title: "Số điện thoại", value: record.phone)
                CopyRow(title: "Nhà cung cấp", value: record.provider)
                CopyRow(title: "OTP", value: record.otp, sensitive: true)
                LabeledContent("Trạng thái", value: record.status)
            }
            Section {
                Text("Thông tin được lưu cục bộ trên thiết bị. Chỉ nhập và sử dụng số điện thoại từ nhà cung cấp hợp pháp mà bạn có quyền sử dụng.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .navigationTitle("Chi tiết")
    }
}

struct CopyRow: View {
    let title: String
    let value: String
    var sensitive = false
    @State private var revealed = false

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.caption).foregroundStyle(.secondary)
                Text(sensitive && !revealed ? String(repeating: "•", count: min(value.count, 14)) : (value.isEmpty ? "Chưa nhập" : value))
                    .textSelection(.enabled)
            }
            Spacer()
            if sensitive {
                Button(revealed ? "Ẩn" : "Hiện") { revealed.toggle() }
                    .font(.caption)
            }
            Button {
                UIPasteboard.general.string = value
            } label: {
                Image(systemName: "doc.on.doc")
            }
            .disabled(value.isEmpty)
        }
    }
}
