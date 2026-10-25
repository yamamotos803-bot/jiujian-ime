import SwiftUI

@main
struct JiuJianApp: App {
    var body: some Scene {
        WindowGroup {
            ContentView()
        }
    }
}

struct ContentView: View {
    @State private var text = ""

    var body: some View {
        NavigationView {
            Form {
                Section("开启键盘") {
                    Text("1. 打开「设置 → 通用 → 键盘 → 键盘 → 添加新键盘」")
                    Text("2. 在「第三方键盘」里选择「九键滑行」")
                    Text("3. 不需要打开「允许完全访问」")
                    Button("打开设置") {
                        if let url = URL(string: UIApplication.openSettingsURLString) {
                            UIApplication.shared.open(url)
                        }
                    }
                }

                Section("试一试") {
                    TextEditor(text: $text)
                        .frame(minHeight: 120)
                }

                Section("怎么用") {
                    Text("点击：和普通九键一样，逐个点拼音所在的键。")
                    Text("滑行：手指按住拼音的第一个字母所在的键，依次划过后面字母所在的键，在最后一个字母的键上松手。同一个键上连续的字母不用重复，例如 shi 只需从 7 划到 4。")
                    Text("可以一笔划一个字，也可以一笔划完整个词；点击和滑行可以混用。")
                    Text("左侧栏可以指定第一个字的拼音，候选栏右侧的箭头可以展开更多候选。")
                }

                Section("隐私") {
                    Text("本输入法不申请「完全访问」。没有完全访问权限时，iOS 系统禁止键盘联网，你输入的内容不会离开这台手机。")
                    Text("本应用不包含任何联网、统计或广告代码。常用词记录只保存在键盘自己的存储空间里。")
                }

                Section("致谢") {
                    Text("词库来自 Android 开源项目 Google 拼音输入法（Apache License 2.0）。")
                }
            }
            .navigationTitle("九键滑行")
        }
        .navigationViewStyle(.stack)
    }
}
