import Foundation
import GrainyCore

/// Lightweight reactive English / Vietnamese localizer driven by `AppSettings.language`.
/// Updates all SwiftUI views instantly when the user toggles language in Profile Settings.
public enum L10n {
    public static func t(_ en: String, vi: String, language: AppLanguage) -> String {
        switch language {
        case .english: en
        case .vietnamese: vi
        }
    }

    public static func tabTitle(_ tab: RootTab, language: AppLanguage) -> String {
        switch (tab, language) {
        case (.camera, .english): "CAMERA"
        case (.camera, .vietnamese): "CHỤP"
        case (.cameras, .english): "CAMERAS"
        case (.cameras, .vietnamese): "MÁY ẢNH"
        case (.film, .english): "FILM"
        case (.film, .vietnamese): "PHIM"
        case (.gallery, .english): "GALLERY"
        case (.gallery, .vietnamese): "THƯ VIỆN"
        case (.profile, .english): "PROFILE"
        case (.profile, .vietnamese): "HỒ SƠ"
        }
    }

    public static func galleryFilterTitle(_ filter: GalleryFilter, language: AppLanguage) -> String {
        switch (filter, language) {
        case (.all, .english): "ALL"
        case (.all, .vietnamese): "TẤT CẢ"
        case (.favorites, .english): "FAVORITES"
        case (.favorites, .vietnamese): "YÊU THÍCH"
        case (.albums, .english): "ALBUMS"
        case (.albums, .vietnamese): "ALBUM"
        case (.filmRolls, .english): "FILM ROLLS"
        case (.filmRolls, .vietnamese): "CUỘN PHIM"
        }
    }

    public static func paywallKicker(_ context: PaywallContext, language: AppLanguage) -> String {
        guard language == .vietnamese else { return context.editorialKicker }
        switch context {
        case .generalMembership: return "THÀNH VIÊN GRAINY PRO"
        case .lockedCamera: return "BỘ SƯU TẬP MÁY ẢNH"
        case .lockedFilmStock: return "KHO CUỘN PHIM"
        case .lockedSimulation: return "MÔ PHỎNG PHIM"
        case .cameraLabRecipeLimit: return "KHO CÔNG THỨC BUỒNG TỐI"
        case .recipeStudioPro: return "PHÒNG CÔNG THỨC FUJIFILM"
        case .advancedFilmRoll: return "CUỘN PHIM NÂNG CAO"
        case .highResolutionExport: return "ĐỘ PHÂN GIẢI IN ẤN"
        }
    }

    public static func paywallHeadline(_ context: PaywallContext, language: AppLanguage) -> String {
        guard language == .vietnamese else { return context.editorialHeadline }
        switch context {
        case .generalMembership:
            return "Mỗi chiếc máy ảnh kể một câu chuyện riêng."
        case .lockedCamera(let cameraName, _):
            return "Chụp với \(cameraName) & trọn bộ sưu tập máy ảnh."
        case .lockedFilmStock(let stockName):
            return "Lắp cuộn phim \(stockName) & toàn bộ 19 dòng phim."
        case .lockedSimulation(let simulationName):
            return "Mở khóa \(simulationName) & toàn bộ 11 giả lập phim."
        case .cameraLabRecipeLimit:
            return "Xây dựng thư viện công thức phim không giới hạn."
        case .recipeStudioPro:
            return "Làm chủ toàn bộ Tone, Color Chrome & White Balance Shift."
        case .advancedFilmRoll:
            return "Lắp cuộn phim 24 & 36 tấm với chế độ Khóa Buồng Tối."
        case .highResolutionExport:
            return "Giữ trọn độ sắc nét 12MP–48MP & hạt phim nguyên bản."
        }
    }

    public static func paywallSubheadline(_ context: PaywallContext, language: AppLanguage) -> String {
        guard language == .vietnamese else { return context.editorialSubheadline }
        switch context {
        case .generalMembership:
            return "Mở khóa toàn bộ máy số giả lập phim, máy phim 35mm, 19 cuộn phim, 11 giả lập Fujifilm, công thức không giới hạn và xuất ảnh gốc Display P3."
        case .lockedCamera:
            return "Sở hữu lẻ từng gói máy ảnh hoặc mở khóa toàn bộ bộ sưu tập máy ảnh với GRAINY Pro."
        case .lockedFilmStock:
            return "Lắp các cuộn phim slide, phim đêm 800T, đen trắng ISO 3200 và phim thử nghiệm vào mọi máy phim tương thích."
        case .lockedSimulation:
            return "Mở khóa Classic Negative, Nostalgic Negative, ETERNA, Bleach Bypass, ACROS và chia sẻ công thức."
        case .cameraLabRecipeLimit:
            return "Gói Miễn phí hỗ trợ tối đa \(SubscriptionState.freeTierCustomRecipeLimit) công thức tùy chỉnh. Nâng cấp để tạo, nhập/xuất và đồng bộ không giới hạn."
        case .recipeStudioPro:
            return "Nhập, xuất và chia sẻ công thức tùy chỉnh với đầy đủ Dynamic Range, Color Chrome và cân bằng trắng 2 trục."
        case .advancedFilmRoll:
            return "Trải nghiệm cảm giác chụp phim thật: khóa kín cuộn phim ở chế độ Blind Mode cho tới tấm cuối cùng rồi tráng ra tờ ảnh contact sheet."
        case .highResolutionExport:
            return "Xuất ảnh đúng độ phân giải cảm biến gốc theo chuẩn màu Display P3 kèm đầy đủ thông số EXIF."
        }
    }
}
