import SwiftUI

public extension View {
    /// Inline-заголовок навбара. `navigationBarTitleDisplayMode` доступен только на iOS,
    /// поэтому спрятан за #if — модули при этом собираются и на macOS-хосте для тестов.
    func inlineNavTitle(_ title: String) -> some View {
        #if os(iOS)
        return self.navigationTitle(title).navigationBarTitleDisplayMode(.inline)
        #else
        return self.navigationTitle(title)
        #endif
    }

    /// Скрыть навбар (для экранов с собственной шапкой). На macOS-хосте — no-op.
    @ViewBuilder
    func hiddenNavBar() -> some View {
        #if os(iOS)
        self.toolbar(.hidden, for: .navigationBar)
        #else
        self
        #endif
    }

    func largeNavTitle(_ title: String) -> some View {
        #if os(iOS)
        return self.navigationTitle(title).navigationBarTitleDisplayMode(.large)
        #else
        return self.navigationTitle(title)
        #endif
    }

    /// Без автокапитализации (теги, коды). iOS-модификатор; на macOS-хосте — no-op.
    @ViewBuilder
    func noAutocapitalization() -> some View {
        #if os(iOS)
        self.textInputAutocapitalization(.never)
        #else
        self
        #endif
    }

    /// Числовая клавиатура для полей-лимитов. На macOS-хосте — no-op.
    @ViewBuilder
    func numericKeyboard() -> some View {
        #if os(iOS)
        self.keyboardType(.numberPad)
        #else
        self
        #endif
    }

    /// Клавиатура «числа и пунктуация» для полей конфига (десятичные, суффиксы единиц).
    @ViewBuilder
    func numbersAndPunctuationKeyboard() -> some View {
        #if os(iOS)
        self.keyboardType(.numbersAndPunctuation)
        #else
        self
        #endif
    }

    /// Пейджер без системных точек (онбординг рисует свои). `.page` есть только
    /// на iOS; на macOS-хосте (тесты) остаётся дефолтный стиль TabView.
    @ViewBuilder
    func pagedTabViewStyle() -> some View {
        #if os(iOS)
        self.tabViewStyle(.page(indexDisplayMode: .never))
        #else
        self
        #endif
    }

    /// Полноэкранная модалка на iOS; на macOS-хосте (тесты) падает на sheet.
    @ViewBuilder
    func recallFullScreenCover<Content: View>(
        isPresented: Binding<Bool>,
        onDismiss: (() -> Void)? = nil,
        @ViewBuilder content: @escaping () -> Content
    ) -> some View {
        #if os(iOS)
        self.fullScreenCover(isPresented: isPresented, onDismiss: onDismiss, content: content)
        #else
        self.sheet(isPresented: isPresented, onDismiss: onDismiss, content: content)
        #endif
    }
}
