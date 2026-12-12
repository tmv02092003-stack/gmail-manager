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
    @State private var demoNumber = "Chưa tạo số thử nghiệm"
    @State private var demoOTP = ""
    @State private var demoMessage = "Chưa có tin nhắn thử nghiệm."

    private let statuses = ["Đang chuẩn bị", "Chờ xác minh", "Hoàn tất"]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    headerCard

                    Button {
                        generateDetails()
                        showingForm = true
                    } label: {
                        HStack(spacing: 14) {
                            Image(systemName: "plus")
                                .font(.title3.bold())
                                .foregroundStyle(.white)
                                .frame(width: 44, height: 44)
                                .background(Color.blue, in: RoundedRectangle(cornerRadius: 14))
                            VStack(alignment: .leading, spacing: 3) {
                                Text("Tạo thông tin mới")
                                    .font(.headline)
                                    .foregroundStyle(.primary)
                                Text("Tạo tên người dùng và mật khẩu gợi ý")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.footnote.bold())
                                .foregroundStyle(.tertiary)
                        }
                        .padding(18)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color(uiColor: .secondarySystemGroupedBackground),
                                    in: RoundedRectangle(cornerRadius: 20))
                    }
                    .buttonStyle(.plain)

                    HStack {
                        Text("DANH SÁCH ĐÃ LƯU")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(.secondary)
                        Spacer()
                        Text("\(store.records.count) mục")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.top, 2)

                    if store.records.isEmpty {
                        VStack(spacing: 10) {
                            Image(systemName: "tray")
                                .font(.system(size: 30))
                                .foregroundStyle(.tertiary)
                            Text("Chưa có thông tin")
                                .font(.headline)
                            Text("Các thông tin bạn lưu sẽ xuất hiện ở đây.")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                                .multilineTextAlignment(.center)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 34)
                        .background(Color(uiColor: .secondarySystemGroupedBackground),
                                    in: RoundedRectangle(cornerRadius: 20))
                    } else {
                        ForEach(store.records) { record in
                            NavigationLink {
                                RecordDetailView(record: record)
                            } label: {
                                HStack(spacing: 13) {
                                    Image(systemName: "envelope.fill")
                                        .font(.title3)
                                        .foregroundStyle(Color.blue)
                                        .frame(width: 44, height: 44)
                                        .background(Color.blue.opacity(0.10),
                                                    in: RoundedRectangle(cornerRadius: 13))
                                    VStack(alignment: .leading, spacing: 5) {
                                        Text(record.username)
                                            .font(.headline)
                                            .foregroundStyle(.primary)
                                            .lineLimit(1)
                                        Text(record.status)
                                            .font(.caption)
                                            .foregroundStyle(record.status == "Hoàn tất" ? .green : .secondary)
                                    }
                                    Spacer()
                                    Image(systemName: "chevron.right")
                                        .font(.caption.bold())
                                        .foregroundStyle(.tertiary)
                                }
                                .padding(15)
                                .background(Color(uiColor: .secondarySystemGroupedBackground),
                                            in: RoundedRectangle(cornerRadius: 18))
                            }
                            .buttonStyle(.plain)
                        }
                        .onDelete(perform: store.remove)
                    }

                    Text("Dữ liệu được lưu trên thiết bị. Việc đăng ký và xác minh tài khoản được bạn thực hiện trực tiếp trên Google.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .padding(.top, 4)
                }
                .padding(.horizontal, 18)
                .padding(.top, 16)
                .padding(.bottom, 28)
                .frame(maxWidth: 680)
                .frame(maxWidth: .infinity)
            }
            .background(Color(uiColor: .systemGroupedBackground).ignoresSafeArea())
            .navigationTitle("GMAIL MANAGER")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if !store.records.isEmpty {
                    EditButton()
                }
            }
            .sheet(isPresented: $showingForm) {
                NavigationStack {
                    Form {
                        Section("SMS thử nghiệm miễn phí") {
                            Text("Mô phỏng luồng nhận SMS ngay trên thiết bị. Đây không phải số điện thoại thật và không nhận OTP từ Google hoặc game bên ngoài.")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                            LabeledContent("Số thử nghiệm", value: demoNumber)
                            LabeledContent("Tin nhắn", value: demoMessage)
                            if !demoOTP.isEmpty {
                                LabeledContent("Mã thử nghiệm", value: demoOTP)
                            }
                            Button("Tạo dữ liệu thử nghiệm") {
                                let suffix = String(Int.random(in: 1000...9999))
                                demoNumber = "DEMO-\\(suffix)"
                                demoOTP = ""
                                demoMessage = "Đang chờ tin nhắn mô phỏng…"
                                phone = demoNumber
                                provider = "SMS mô phỏng"
                                otp = ""
                            }
                            Button("Mô phỏng SMS đến") {
                                guard demoNumber != "Chưa tạo số thử nghiệm" else { return }
                                demoOTP = String(format: "%06d", Int.random(in: 0...999999))
                                demoMessage = "Tin nhắn thử nghiệm: mã xác nhận DEMO là \\(demoOTP). Không dùng để xác minh dịch vụ thật."
                                phone = demoNumber
                                provider = "SMS mô phỏng"
                                otp = demoOTP
                            }
                            .disabled(demoNumber == "Chưa tạo số thử nghiệm")
                        }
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
        .tint(.blue)
    }

    private var headerCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Image(systemName: "envelope.badge.shield.half.filled")
                    .font(.title2)
                    .foregroundStyle(.white)
                    .frame(width: 48, height: 48)
                    .background(.white.opacity(0.18), in: RoundedRectangle(cornerRadius: 15))
                Spacer()
                Text("QUẢN LÝ TÀI KHOẢN")
                    .font(.caption2.weight(.bold))
                    .tracking(1)
                    .foregroundStyle(.white.opacity(0.85))
            }
            Text("GMAIL MANAGER")
                .font(.system(size: 29, weight: .bold, design: .rounded))
                .foregroundStyle(.white)
            Text("Chuẩn bị và quản lý thông tin đăng ký Gmail của bạn trong một nơi.")
                .font(.subheadline)
                .foregroundStyle(.white.opacity(0.9))
                .fixedSize(horizontal: false, vertical: true)
            HStack(alignment: .top, spacing: 9) {
                Image(systemName: "hand.raised.fill")
                Text("Bạn tự đăng ký và xác minh trực tiếp trên Google.")
                    .fixedSize(horizontal: false, vertical: true)
            }
            .font(.footnote.weight(.medium))
            .foregroundStyle(.white)
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.white.opacity(0.15), in: RoundedRectangle(cornerRadius: 13))
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            LinearGradient(colors: [Color(red: 0.10, green: 0.42, blue: 0.88),
                                    Color(red: 0.20, green: 0.62, blue: 0.94)],
                           startPoint: .topLeading, endPoint: .bottomTrailing),
            in: RoundedRectangle(cornerRadius: 23)
        )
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
