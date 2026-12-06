// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

/// The mixer's equalizer: each app's curve, each output's curve, the bands,
/// the presets and saving one's own.
struct EqualizerStrings {
    let title: String
    let openEditor: String
    let caption: String
    let editOutput: String
    /// `EqualizerBand` order.
    let bands: [String]
    let preamp: String
    let auto: String
    /// `EqualizerPreset` order.
    let presets: [String]
    let custom: String
    let yourPresets: String
    let savePreset: String
    let presetName: String
    let save: String
    let cancel: String
    let deletePreset: String
    let resetFlat: String
    let otherCurveHint: String
    let airPlayNote: String
    let back: String

    func band(_ band: EqualizerBand) -> String { bands[band.rawValue] }
    func preset(_ preset: EqualizerPreset) -> String {
        presets[EqualizerPreset.allCases.firstIndex(of: preset) ?? 0]
    }

    static func localized(_ language: AppLanguage) -> EqualizerStrings {
        switch language {
        case .enUS: return .init(
            title: "Equalizer",
            openEditor: "Equalizer…",
            caption: "Shape how apps sound. Open an app’s curve from its row; the output’s curve applies to every app playing there.",
            editOutput: "Edit Output Curve…",
            bands: ["Bass", "Low Mid", "Mid", "High Mid", "Treble"],
            preamp: "Preamp",
            auto: "Auto",
            presets: ["Flat", "Bass Boost", "Bass Reducer", "Treble Boost", "Vocal", "Loudness", "Late Night", "Podcast"],
            custom: "Custom",
            yourPresets: "Your Presets",
            savePreset: "Save Preset…",
            presetName: "Preset name",
            save: "Save",
            cancel: "Cancel",
            deletePreset: "Delete Preset",
            resetFlat: "Reset to Flat",
            otherCurveHint: "The dashed line is the other curve. Both play together.",
            airPlayNote: "The equalizer doesn’t apply on AirPlay speakers.",
            back: "Back")
        case .ptBR: return .init(
            title: "Equalizador",
            openEditor: "Equalizador…",
            caption: "Ajuste o som dos apps. Abra a curva de um app na linha dele; a curva da saída vale para todos os apps tocando nela.",
            editOutput: "Editar Curva da Saída…",
            bands: ["Graves", "Médios Graves", "Médios", "Médios Agudos", "Agudos"],
            preamp: "Pré-amp",
            auto: "Auto",
            presets: ["Plano", "Reforço de Graves", "Redutor de Graves", "Reforço de Agudos", "Vocal", "Loudness", "Noite", "Podcast"],
            custom: "Personalizado",
            yourPresets: "Seus Ajustes",
            savePreset: "Salvar Ajuste…",
            presetName: "Nome do ajuste",
            save: "Salvar",
            cancel: "Cancelar",
            deletePreset: "Apagar Ajuste",
            resetFlat: "Redefinir para Plano",
            otherCurveHint: "A linha tracejada é a outra curva. As duas tocam juntas.",
            airPlayNote: "O equalizador não se aplica a alto-falantes AirPlay.",
            back: "Voltar")
        case .tr: return .init(
            title: "Ekolayzer",
            openEditor: "Ekolayzer…",
            caption: "Uygulamaların sesini şekillendirin. Bir uygulamanın eğrisini kendi satırından açın; çıkışın eğrisi orada çalan tüm uygulamalara uygulanır.",
            editOutput: "Çıkış Eğrisini Düzenle…",
            bands: ["Bas", "Alt Orta", "Orta", "Üst Orta", "Tiz"],
            preamp: "Ön Yükseltici",
            auto: "Otomatik",
            presets: ["Düz", "Bas Artırma", "Bas Azaltma", "Tiz Artırma", "Vokal", "Yükseklik", "Gece Geç Saat", "Podcast"],
            custom: "Özel",
            yourPresets: "Hazır Ayarlarınız",
            savePreset: "Hazır Ayarı Kaydet…",
            presetName: "Hazır ayar adı",
            save: "Kaydet",
            cancel: "Vazgeç",
            deletePreset: "Hazır Ayarı Sil",
            resetFlat: "Düze Sıfırla",
            otherCurveHint: "Kesikli çizgi diğer eğridir. İkisi birlikte çalar.",
            airPlayNote: "Ekolayzer AirPlay hoparlörlerinde uygulanmaz.",
            back: "Geri")
        case .ru: return .init(
            title: "Эквалайзер",
            openEditor: "Эквалайзер…",
            caption: "Настройте звучание приложений. Кривую приложения открывайте в его строке; кривая выхода действует на все приложения, играющие через него.",
            editOutput: "Изменить кривую выхода…",
            bands: ["Басы", "Нижние средние", "Средние", "Верхние средние", "Высокие"],
            preamp: "Предусиление",
            auto: "Авто",
            presets: ["Ровно", "Больше басов", "Меньше басов", "Больше высоких", "Вокал", "Громкость", "Ночной режим", "Подкаст"],
            custom: "Свой",
            yourPresets: "Ваши пресеты",
            savePreset: "Сохранить пресет…",
            presetName: "Название пресета",
            save: "Сохранить",
            cancel: "Отменить",
            deletePreset: "Удалить пресет",
            resetFlat: "Сбросить до ровного",
            otherCurveHint: "Пунктир — другая кривая. Обе звучат вместе.",
            airPlayNote: "Эквалайзер не применяется к колонкам AirPlay.",
            back: "Назад")
        case .es: return .init(
            title: "Ecualizador",
            openEditor: "Ecualizador…",
            caption: "Ajusta cómo suenan las apps. Abre la curva de una app desde su fila; la curva de la salida se aplica a todas las apps que suenan en ella.",
            editOutput: "Editar curva de la salida…",
            bands: ["Graves", "Medios graves", "Medios", "Medios agudos", "Agudos"],
            preamp: "Preamplificador",
            auto: "Auto",
            presets: ["Plano", "Más graves", "Menos graves", "Más agudos", "Voz", "Sonoridad", "Noche", "Pódcast"],
            custom: "Personalizado",
            yourPresets: "Tus ajustes",
            savePreset: "Guardar ajuste…",
            presetName: "Nombre del ajuste",
            save: "Guardar",
            cancel: "Cancelar",
            deletePreset: "Eliminar ajuste",
            resetFlat: "Restablecer a plano",
            otherCurveHint: "La línea discontinua es la otra curva. Ambas suenan juntas.",
            airPlayNote: "El ecualizador no se aplica a los altavoces AirPlay.",
            back: "Atrás")
        case .sk: return .init(
            title: "Ekvalizér",
            openEditor: "Ekvalizér…",
            caption: "Upravte zvuk aplikácií. Krivku aplikácie otvoríte v jej riadku; krivka výstupu platí pre všetky aplikácie, ktoré na ňom hrajú.",
            editOutput: "Upraviť krivku výstupu…",
            bands: ["Basy", "Nižšie stredy", "Stredy", "Vyššie stredy", "Výšky"],
            preamp: "Predzosilnenie",
            auto: "Automaticky",
            presets: ["Rovné", "Viac basov", "Menej basov", "Viac výšok", "Vokály", "Hlasitosť", "Noc", "Podcast"],
            custom: "Vlastné",
            yourPresets: "Vaše predvoľby",
            savePreset: "Uložiť predvoľbu…",
            presetName: "Názov predvoľby",
            save: "Uložiť",
            cancel: "Zrušiť",
            deletePreset: "Vymazať predvoľbu",
            resetFlat: "Obnoviť na rovné",
            otherCurveHint: "Prerušovaná čiara je druhá krivka. Obe hrajú spolu.",
            airPlayNote: "Ekvalizér sa na reproduktory AirPlay nevzťahuje.",
            back: "Späť")
        case .de: return .init(
            title: "Equalizer",
            openEditor: "Equalizer …",
            caption: "Passe den Klang von Apps an. Die Kurve einer App öffnest du in ihrer Zeile; die Kurve der Ausgabe gilt für alle Apps, die dort spielen.",
            editOutput: "Kurve der Ausgabe bearbeiten …",
            bands: ["Bass", "Untere Mitten", "Mitten", "Obere Mitten", "Höhen"],
            preamp: "Vorverstärker",
            auto: "Auto",
            presets: ["Linear", "Bass verstärken", "Bass reduzieren", "Höhen verstärken", "Gesang", "Loudness", "Spät abends", "Podcast"],
            custom: "Eigene",
            yourPresets: "Deine Presets",
            savePreset: "Preset sichern …",
            presetName: "Name des Presets",
            save: "Sichern",
            cancel: "Abbrechen",
            deletePreset: "Preset löschen",
            resetFlat: "Auf linear zurücksetzen",
            otherCurveHint: "Die gestrichelte Linie ist die andere Kurve. Beide spielen zusammen.",
            airPlayNote: "Der Equalizer gilt nicht für AirPlay-Lautsprecher.",
            back: "Zurück")
        case .fr: return .init(
            title: "Égaliseur",
            openEditor: "Égaliseur…",
            caption: "Réglez le son des apps. Ouvrez la courbe d’une app depuis sa ligne ; la courbe de la sortie s’applique à toutes les apps qui y jouent.",
            editOutput: "Modifier la courbe de la sortie…",
            bands: ["Graves", "Bas médiums", "Médiums", "Hauts médiums", "Aigus"],
            preamp: "Préampli",
            auto: "Auto",
            presets: ["Plat", "Graves renforcés", "Graves réduits", "Aigus renforcés", "Voix", "Loudness", "Tard le soir", "Podcast"],
            custom: "Personnalisé",
            yourPresets: "Vos préréglages",
            savePreset: "Enregistrer le préréglage…",
            presetName: "Nom du préréglage",
            save: "Enregistrer",
            cancel: "Annuler",
            deletePreset: "Supprimer le préréglage",
            resetFlat: "Revenir à plat",
            otherCurveHint: "La ligne pointillée est l’autre courbe. Les deux jouent ensemble.",
            airPlayNote: "L’égaliseur ne s’applique pas aux haut-parleurs AirPlay.",
            back: "Retour")
        case .it: return .init(
            title: "Equalizzatore",
            openEditor: "Equalizzatore…",
            caption: "Regola il suono delle app. Apri la curva di un’app dalla sua riga; la curva dell’uscita vale per tutte le app che vi suonano.",
            editOutput: "Modifica curva dell’uscita…",
            bands: ["Bassi", "Medio-bassi", "Medi", "Medio-alti", "Alti"],
            preamp: "Preamplificatore",
            auto: "Auto",
            presets: ["Piatto", "Più bassi", "Meno bassi", "Più alti", "Voce", "Loudness", "Notte", "Podcast"],
            custom: "Personalizzato",
            yourPresets: "I tuoi preset",
            savePreset: "Salva preset…",
            presetName: "Nome del preset",
            save: "Salva",
            cancel: "Annulla",
            deletePreset: "Elimina preset",
            resetFlat: "Ripristina piatto",
            otherCurveHint: "La linea tratteggiata è l’altra curva. Suonano insieme.",
            airPlayNote: "L’equalizzatore non si applica agli altoparlanti AirPlay.",
            back: "Indietro")
        case .ja: return .init(
            title: "イコライザ",
            openEditor: "イコライザ…",
            caption: "アプリの音を調整します。アプリのカーブはその行から開きます。出力のカーブは、その出力で再生されるすべてのアプリに適用されます。",
            editOutput: "出力のカーブを編集…",
            bands: ["低音", "中低音", "中音", "中高音", "高音"],
            preamp: "プリアンプ",
            auto: "自動",
            presets: ["フラット", "低音ブースト", "低音カット", "高音ブースト", "ボーカル", "ラウドネス", "深夜", "ポッドキャスト"],
            custom: "カスタム",
            yourPresets: "自分のプリセット",
            savePreset: "プリセットを保存…",
            presetName: "プリセット名",
            save: "保存",
            cancel: "キャンセル",
            deletePreset: "プリセットを削除",
            resetFlat: "フラットに戻す",
            otherCurveHint: "破線はもう一方のカーブです。両方が一緒に再生されます。",
            airPlayNote: "イコライザはAirPlayスピーカーには適用されません。",
            back: "戻る")
        case .ko: return .init(
            title: "이퀄라이저",
            openEditor: "이퀄라이저…",
            caption: "앱의 소리를 조절합니다. 앱의 곡선은 해당 행에서 열고, 출력의 곡선은 그 출력에서 재생되는 모든 앱에 적용됩니다.",
            editOutput: "출력 곡선 편집…",
            bands: ["저음", "중저음", "중음", "중고음", "고음"],
            preamp: "프리앰프",
            auto: "자동",
            presets: ["플랫", "저음 강화", "저음 감소", "고음 강화", "보컬", "라우드니스", "심야", "팟캐스트"],
            custom: "사용자화",
            yourPresets: "내 프리셋",
            savePreset: "프리셋 저장…",
            presetName: "프리셋 이름",
            save: "저장",
            cancel: "취소",
            deletePreset: "프리셋 삭제",
            resetFlat: "플랫으로 재설정",
            otherCurveHint: "점선은 다른 곡선입니다. 두 곡선이 함께 재생됩니다.",
            airPlayNote: "이퀄라이저는 AirPlay 스피커에는 적용되지 않습니다.",
            back: "뒤로")
        case .uk: return .init(
            title: "Еквалайзер",
            openEditor: "Еквалайзер…",
            caption: "Налаштуйте звучання програм. Криву програми відкривайте в її рядку; крива виходу діє на всі програми, що грають через нього.",
            editOutput: "Змінити криву виходу…",
            bands: ["Баси", "Нижні середні", "Середні", "Верхні середні", "Високі"],
            preamp: "Попереднє підсилення",
            auto: "Авто",
            presets: ["Рівно", "Більше басів", "Менше басів", "Більше високих", "Вокал", "Гучність", "Нічний режим", "Подкаст"],
            custom: "Власний",
            yourPresets: "Ваші пресети",
            savePreset: "Зберегти пресет…",
            presetName: "Назва пресета",
            save: "Зберегти",
            cancel: "Скасувати",
            deletePreset: "Видалити пресет",
            resetFlat: "Скинути до рівного",
            otherCurveHint: "Пунктир — інша крива. Обидві звучать разом.",
            airPlayNote: "Еквалайзер не застосовується до колонок AirPlay.",
            back: "Назад")
        case .zhHans: return .init(
            title: "均衡器",
            openEditor: "均衡器…",
            caption: "调整 App 的声音。App 的曲线从其所在行打开；输出的曲线适用于在该输出上播放的所有 App。",
            editOutput: "编辑输出曲线…",
            bands: ["低音", "中低音", "中音", "中高音", "高音"],
            preamp: "前置放大",
            auto: "自动",
            presets: ["平直", "低音增强", "低音减弱", "高音增强", "人声", "响度", "深夜", "播客"],
            custom: "自定",
            yourPresets: "我的预设",
            savePreset: "存储预设…",
            presetName: "预设名称",
            save: "存储",
            cancel: "取消",
            deletePreset: "删除预设",
            resetFlat: "恢复为平直",
            otherCurveHint: "虚线是另一条曲线，两者同时生效。",
            airPlayNote: "均衡器不适用于 AirPlay 扬声器。",
            back: "返回")
        case .zhTW: return .init(
            title: "等化器",
            openEditor: "等化器…",
            caption: "調整 App 的聲音。App 的曲線從其所在列打開；輸出的曲線適用於在該輸出播放的所有 App。",
            editOutput: "編輯輸出曲線…",
            bands: ["低音", "中低音", "中音", "中高音", "高音"],
            preamp: "前級放大",
            auto: "自動",
            presets: ["平坦", "低音增強", "低音減弱", "高音增強", "人聲", "響度", "深夜", "Podcast"],
            custom: "自訂",
            yourPresets: "我的預設",
            savePreset: "儲存預設…",
            presetName: "預設名稱",
            save: "儲存",
            cancel: "取消",
            deletePreset: "刪除預設",
            resetFlat: "重置為平坦",
            otherCurveHint: "虛線是另一條曲線，兩者會一起作用。",
            airPlayNote: "等化器不適用於 AirPlay 揚聲器。",
            back: "返回")
        case .zhHK: return .init(
            title: "等化器",
            openEditor: "等化器…",
            caption: "調整 App 的聲音。App 的曲線從其所在行打開；輸出的曲線適用於在該輸出播放的所有 App。",
            editOutput: "編輯輸出曲線…",
            bands: ["低音", "中低音", "中音", "中高音", "高音"],
            preamp: "前級放大",
            auto: "自動",
            presets: ["平坦", "低音增強", "低音減弱", "高音增強", "人聲", "響度", "深夜", "Podcast"],
            custom: "自訂",
            yourPresets: "我的預設",
            savePreset: "儲存預設…",
            presetName: "預設名稱",
            save: "儲存",
            cancel: "取消",
            deletePreset: "刪除預設",
            resetFlat: "重設為平坦",
            otherCurveHint: "虛線是另一條曲線，兩者會一起作用。",
            airPlayNote: "等化器不適用於 AirPlay 揚聲器。",
            back: "返回")
        }
    }
}
