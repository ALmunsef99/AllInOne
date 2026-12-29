import SwiftUI

/// شرح ربط Apple Pay بالمصاريف عن طريق أتمتة الاختصارات
struct ApplePaySetupView: View {
    private let steps = [
        "افتح تطبيق «الاختصارات» (Shortcuts)، ثم تبويب «الأتمتة» (Automation) واضغط +.",
        "اختر «المعاملة» (Transaction)، وفي بعض الإصدارات اسمها «المحفظة» (Wallet).",
        "حدد بطاقاتك، واختر «تشغيل فوراً» (Run Immediately)، ثم «التالي».",
        "اختر «أتمتة جديدة فارغة»، وابحث عن «كل شي» واختر الأمر «تسجيل مصروف».",
        "اضغط خانة «المبلغ» واختر «إدخال الاختصار» (Shortcut Input)، ثم اضغط عليه وحدد «المبلغ» (Amount).",
        "اضغط خانة «المحل» وسوّ نفس الشي، لكن حدد «التاجر» (Merchant).",
        "اضغط «تم». جرّبها بأول دفعة، والمفروض يوصلك إشعار بالمبلغ المسجل."
    ]

    var body: some View {
        List {
            Section {
                ForEach(Array(steps.enumerated()), id: \.offset) { index, step in
                    HStack(alignment: .top, spacing: 12) {
                        Text(Fmt.localDigits(index + 1))
                            .font(.headline)
                            .foregroundStyle(.white)
                            .frame(width: 28, height: 28)
                            .background(Theme.accent, in: Circle())
                        Text(step)
                    }
                    .padding(.vertical, 2)
                }
                if let url = URL(string: "shortcuts://") {
                    Link("فتح تطبيق الاختصارات", destination: url)
                }
            } header: {
                Text("مرة واحدة فقط")
            }
            Section("مهم تعرف") {
                Text("يسجل الدفع بتقريب الجوال أو الساعة من جهاز الدفع. الشراء من المواقع والتطبيقات، والدفع بالبطاقة نفسها، والتحويلات قد لا تتسجل.")
                Text("الفئة تُخمَّن من اسم المحل. إذا عدّلتها مرة، تُستخدم نفس الفئة لهذا المحل بعدها.")
                Text("إذا دفعت بعملة أجنبية يُسجل الرقم كما هو، ويظهر النص الأصلي في الملاحظة حتى تعدله.")
            }
        }
        .navigationTitle("ربط Apple Pay")
        .navigationBarTitleDisplayMode(.inline)
    }
}
