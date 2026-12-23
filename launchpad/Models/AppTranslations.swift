// Translation data only. TextKey and fallback rules live in AppSettings+Localization.
extension AppSettings {
    nonisolated static let localized: [TextKey: [Language: String]] = [
        .iconSize: [
            .simplifiedChinese: "图标大小", .traditionalChinese: "圖示大小", .japanese: "アイコンのサイズ", .korean: "아이콘 크기",
            .english: "Icon Size", .french: "Taille des icônes", .german: "Symbolgröße", .spanish: "Tamaño de los iconos", .arabic: "حجم الأيقونات"
        ],
        .iconSmall: [
            .simplifiedChinese: "小", .traditionalChinese: "小", .japanese: "小", .korean: "작게",
            .english: "Small", .french: "Petite", .german: "Klein", .spanish: "Pequeño", .arabic: "صغير"
        ],
        .iconMedium: [
            .simplifiedChinese: "中", .traditionalChinese: "中", .japanese: "中", .korean: "중간",
            .english: "Medium", .french: "Moyenne", .german: "Mittel", .spanish: "Mediano", .arabic: "متوسط"
        ],
        .iconLarge: [
            .simplifiedChinese: "大", .traditionalChinese: "大", .japanese: "大", .korean: "크게",
            .english: "Large", .french: "Grande", .german: "Groß", .spanish: "Grande", .arabic: "كبير"
        ],
        .loginPromptTitle: [
            .simplifiedChinese: "登录时自动启动 LaunchSpace？",
            .traditionalChinese: "登入時自動啟動 LaunchSpace？",
            .japanese: "ログイン時にLaunchSpaceを開きますか？",
            .korean: "로그인할 때 LaunchSpace를 열까요?",
            .english: "Open LaunchSpace at login?",
            .french: "Ouvrir LaunchSpace à l’ouverture de session ?",
            .german: "LaunchSpace bei der Anmeldung öffnen?",
            .spanish: "¿Abrir LaunchSpace al iniciar sesión?",
            .arabic: "هل تريد فتح LaunchSpace عند تسجيل الدخول؟"
        ],
        .loginPromptMessage: [
            .simplifiedChinese: "登录 Mac 后即可使用快捷键打开启动台。你可以随时在「设置」的「通用」中更改此选项。",
            .traditionalChinese: "登入 Mac 後即可使用快速鍵開啟啟動台。你可以隨時在「設定」的「一般」中更改此選項。",
            .japanese: "MacにログインするとすぐにショートカットでLaunchSpaceを開けます。この設定は「設定」＞「一般」でいつでも変更できます。",
            .korean: "Mac에 로그인하자마자 단축키로 LaunchSpace를 열 수 있습니다. 설정 > 일반에서 언제든지 변경할 수 있습니다.",
            .english: "Use your shortcut as soon as you sign in to your Mac. You can change this anytime in Settings > General.",
            .french: "Utilisez votre raccourci dès l’ouverture de session sur votre Mac. Vous pouvez modifier ce choix dans Réglages > Général.",
            .german: "So kannst du den Kurzbefehl direkt nach der Anmeldung am Mac verwenden. Unter „Einstellungen“ > „Allgemein“ lässt sich dies jederzeit ändern.",
            .spanish: "Podrás usar el atajo en cuanto inicies sesión en el Mac. Puedes cambiar esta opción en Ajustes > General.",
            .arabic: "استخدم الاختصار فور تسجيل الدخول إلى Mac. يمكنك تغيير هذا الخيار في أي وقت من الإعدادات > عام."
        ],
        .loginEnable: [
            .simplifiedChinese: "开启", .traditionalChinese: "開啟", .japanese: "オンにする", .korean: "켜기",
            .english: "Enable", .french: "Activer", .german: "Aktivieren", .spanish: "Activar", .arabic: "تفعيل"
        ],
        .loginNotNow: [
            .simplifiedChinese: "暂不开启", .traditionalChinese: "暫不開啟", .japanese: "今はしない", .korean: "나중에",
            .english: "Not Now", .french: "Pas maintenant", .german: "Nicht jetzt", .spanish: "Ahora no", .arabic: "ليس الآن"
        ],
        .launchFailed: [
            .simplifiedChinese: "无法打开 %@。%@", .traditionalChinese: "無法打開 %@。%@", .japanese: "%@を開けませんでした。%@", .korean: "%@을(를) 열 수 없습니다. %@",
            .english: "Couldn’t open %@. %@", .french: "Impossible d’ouvrir %@. %@", .german: "%@ konnte nicht geöffnet werden. %@", .spanish: "No se ha podido abrir %@. %@", .arabic: "تعذر فتح %@. %@"
        ],
        .trashFailed: [
            .simplifiedChinese: "无法将 %@ 移到废纸篓。",
            .traditionalChinese: "無法將 %@ 移到垃圾桶。",
            .japanese: "%@をゴミ箱に移動できませんでした。",
            .korean: "%@을(를) 휴지통으로 이동할 수 없습니다.",
            .english: "Couldn’t move %@ to the Trash.",
            .french: "Impossible de placer %@ dans la corbeille.",
            .german: "%@ konnte nicht in den Papierkorb gelegt werden.",
            .spanish: "No se ha podido mover %@ a la papelera.",
            .arabic: "تعذر نقل %@ إلى سلة المهملات."
        ],
        .trashForbiddenSystem: [
            .simplifiedChinese: "%@ 是系统应用，无法移除。",
            .traditionalChinese: "%@ 是系統 App，無法移除。",
            .japanese: "%@はシステムアプリのため削除できません。",
            .korean: "%@은(는) 시스템 앱이므로 삭제할 수 없습니다.",
            .english: "%@ is a system app and can’t be removed.",
            .french: "%@ est une app système et ne peut pas être supprimée.",
            .german: "%@ ist eine System-App und kann nicht entfernt werden.",
            .spanish: "%@ es una app del sistema y no se puede eliminar.",
            .arabic: "%@ تطبيق نظام ولا يمكن إزالته."
        ],
        .layoutTooNew: [
            .simplifiedChinese: "此布局由较新版本的 LaunchSpace 创建（格式版本 %d）。",
            .traditionalChinese: "此佈局由較新版本的 LaunchSpace 建立（格式版本 %d）。",
            .japanese: "このレイアウトは新しいバージョンのLaunchSpaceで作成されました（形式 %d）。",
            .korean: "더 최신 버전의 LaunchSpace에서 생성한 레이아웃입니다(형식 %d).",
            .english: "This layout was created by a newer version of LaunchSpace (format %d).",
            .french: "Cette disposition a été créée avec une version plus récente de LaunchSpace (format %d).",
            .german: "Dieses Layout wurde mit einer neueren Version von LaunchSpace erstellt (Format %d).",
            .spanish: "Esta distribución se creó con una versión más reciente de LaunchSpace (formato %d).",
            .arabic: "أُنشئ هذا التخطيط بإصدار أحدث من LaunchSpace (التنسيق %d)."
        ],
        .settings: [
            .simplifiedChinese: "设置", .traditionalChinese: "設定", .japanese: "設定", .korean: "설정",
            .english: "Settings", .french: "Réglages", .german: "Einstellungen", .spanish: "Ajustes", .arabic: "الإعدادات"
        ],
        .systemIntegration: [
            .simplifiedChinese: "系统集成",
            .traditionalChinese: "系統整合",
            .japanese: "システム連携",
            .korean: "시스템 통합",
            .english: "System Integration",
            .french: "Intégration au système",
            .german: "Systemintegration",
            .spanish: "Integración con el sistema",
            .arabic: "تكامل النظام"
        ],
        .scrollDirection: [
            .simplifiedChinese: "滚动方向",
            .traditionalChinese: "捲動方向",
            .japanese: "スクロール方向",
            .korean: "스크롤 방향",
            .english: "Scroll direction",
            .french: "Sens du défilement",
            .german: "Scrollrichtung",
            .spanish: "Dirección de desplazamiento",
            .arabic: "اتجاه التمرير"
        ],
        .horizontalPages: [
            .simplifiedChinese: "横向分页",
            .traditionalChinese: "水平分頁",
            .japanese: "横にページ移動",
            .korean: "가로 페이지",
            .english: "Horizontal pages",
            .french: "Pages horizontales",
            .german: "Horizontal blättern",
            .spanish: "Páginas horizontales",
            .arabic: "صفحات أفقية"
        ],
        .verticalScroll: [
            .simplifiedChinese: "纵向滚动",
            .traditionalChinese: "垂直捲動",
            .japanese: "縦にスクロール",
            .korean: "세로 스크롤",
            .english: "Vertical scrolling",
            .french: "Défilement vertical",
            .german: "Vertikal scrollen",
            .spanish: "Desplazamiento vertical",
            .arabic: "تمرير عمودي"
        ],
        .continuousDescription: [
            .simplifiedChinese: "启动台和文件夹均可上下连续滚动，应用顺序保持不变。",
            .traditionalChinese: "啟動台和檔案夾皆可上下連續捲動，App 順序保持不變。",
            .japanese: "ランチャーとフォルダ内を縦にスクロールできます。アプリの順序は変わりません。",
            .korean: "런처와 폴더에서 앱 순서를 유지하며 위아래로 스크롤합니다.",
            .english: "Scroll continuously in the launcher and folders. App order stays the same.",
            .french: "Faites défiler le lanceur et les dossiers en continu. L’ordre des apps reste inchangé.",
            .german: "Im Launcher und in Ordnern stufenlos scrollen. Die Reihenfolge der Apps bleibt erhalten.",
            .spanish: "Desplázate por el lanzador y las carpetas sin cambiar el orden de las apps.",
            .arabic: "مرّر باستمرار في المشغّل والمجلدات مع الحفاظ على ترتيب التطبيقات."
        ],
        .scrollToEnds: [
            .simplifiedChinese: "滚动到顶部或底部",
            .traditionalChinese: "捲動至頂端或底部",
            .japanese: "先頭または末尾へ移動",
            .korean: "맨 위 또는 아래로 이동",
            .english: "Scroll to top or bottom",
            .french: "Aller en haut ou en bas",
            .german: "Zum Anfang oder Ende",
            .spanish: "Ir al inicio o al final",
            .arabic: "الانتقال إلى الأعلى أو الأسفل"
        ],
        .gridDescription: [
            .simplifiedChinese: "在启动台和文件夹中左右滑动，逐页浏览应用。",
            .traditionalChinese: "在啟動台和檔案夾中左右滑動，逐頁瀏覽 App。",
            .japanese: "ランチャーとフォルダで左右にスワイプしてページを切り替えます。",
            .korean: "런처와 폴더에서 좌우로 쓸어넘겨 페이지를 이동합니다.",
            .english: "Swipe left or right to turn pages in the launcher and folders.",
            .french: "Balayez vers la gauche ou la droite pour changer de page dans le lanceur et les dossiers.",
            .german: "Zum Blättern im Launcher und in Ordnern nach links oder rechts streichen.",
            .spanish: "Desliza a la izquierda o a la derecha para cambiar de página en el lanzador y las carpetas.",
            .arabic: "مرّر إلى اليسار أو اليمين للتنقل بين الصفحات في المشغّل والمجلدات."
        ],
        .localStorage: [
            .simplifiedChinese: "布局和使用记录保存在这台 Mac 上。",
            .traditionalChinese: "佈局和使用記錄儲存在這部 Mac 上。",
            .japanese: "レイアウトと使用履歴はこのMacに保存されます。",
            .korean: "레이아웃과 사용 기록이 이 Mac에 저장됩니다.",
            .english: "Your layout and usage history are stored on this Mac.",
            .french: "La disposition et l’historique d’utilisation sont enregistrés sur ce Mac.",
            .german: "Layout und Nutzungsverlauf werden auf diesem Mac gespeichert.",
            .spanish: "La distribución y el historial de uso se guardan en este Mac.",
            .arabic: "يُحفظ التخطيط وسجل الاستخدام على جهاز Mac هذا."
        ],
        .general: [
            .simplifiedChinese: "通用", .traditionalChinese: "一般", .japanese: "一般", .korean: "일반",
            .english: "General", .french: "Général", .german: "Allgemein", .spanish: "General", .arabic: "عام"
        ],
        .materialStyle: [
            .simplifiedChinese: "背景材质", .traditionalChinese: "背景材質", .japanese: "背景の質感",
            .korean: "배경 소재", .english: "Material", .french: "Matériau",
            .german: "Material", .spanish: "Material", .arabic: "الخامة"
        ],
        .liquidGlass: [
            .simplifiedChinese: "液态玻璃", .traditionalChinese: "液態玻璃", .japanese: "Liquid Glass",
            .korean: "Liquid Glass", .english: "Liquid Glass", .french: "Liquid Glass",
            .german: "Liquid Glass", .spanish: "Liquid Glass", .arabic: "الزجاج السائل"
        ],
        .frostedGlass: [
            .simplifiedChinese: "毛玻璃", .traditionalChinese: "霧面玻璃", .japanese: "すりガラス",
            .korean: "반투명 유리", .english: "Frosted Glass", .french: "Verre dépoli",
            .german: "Milchglas", .spanish: "Vidrio esmerilado", .arabic: "الزجاج المصنفر"
        ],
        .noBackdrop: [
            .simplifiedChinese: "无背景", .traditionalChinese: "無背景", .japanese: "背景なし",
            .korean: "배경 없음", .english: "No Background", .french: "Sans fond",
            .german: "Ohne Hintergrund", .spanish: "Sin fondo", .arabic: "بلا خلفية"
        ],
        .pictureBackdrop: [
            .simplifiedChinese: "图片", .traditionalChinese: "圖片", .japanese: "画像",
            .korean: "이미지", .english: "Image", .french: "Image",
            .german: "Bild", .spanish: "Imagen", .arabic: "صورة"
        ],
        .colorBackdrop: [
            .simplifiedChinese: "纯色", .traditionalChinese: "純色", .japanese: "単色",
            .korean: "단색", .english: "Solid Color", .french: "Couleur unie",
            .german: "Einfarbig", .spanish: "Color sólido", .arabic: "لون موحد"
        ],
        .pictureSource: [
            .simplifiedChinese: "图片来源", .traditionalChinese: "圖片來源", .japanese: "画像の選択",
            .korean: "이미지 소스", .english: "Image Source", .french: "Source",
            .german: "Bildquelle", .spanish: "Origen", .arabic: "مصدر الصورة"
        ],
        .builtInWallpaper: [
            .simplifiedChinese: "内置（随主题）", .traditionalChinese: "內建（依主題）", .japanese: "内蔵（テーマに合わせる）",
            .korean: "내장 이미지(테마에 맞춤)", .english: "Built-in (Match Theme)", .french: "Intégrée (selon le thème)",
            .german: "Integriert (nach Design)", .spanish: "Integrada (según el tema)", .arabic: "مدمجة (حسب المظهر)"
        ],
        .desktopWallpaper: [
            .simplifiedChinese: "桌面墙纸", .traditionalChinese: "桌面背景", .japanese: "デスクトップの壁紙",
            .korean: "데스크탑 배경화면", .english: "Desktop Wallpaper", .french: "Fond d’écran",
            .german: "Schreibtischbild", .spanish: "Fondo de escritorio", .arabic: "خلفية سطح المكتب"
        ],
        .customWallpaper: [
            .simplifiedChinese: "自选图片", .traditionalChinese: "自選圖片", .japanese: "カスタム画像",
            .korean: "사용자 이미지", .english: "Custom Image", .french: "Image personnelle",
            .german: "Eigenes Bild", .spanish: "Imagen propia", .arabic: "صورة مخصصة"
        ],
        .chooseWallpaper: [
            .simplifiedChinese: "选取图片…", .traditionalChinese: "選擇圖片…", .japanese: "画像を選択…",
            .korean: "이미지 선택…", .english: "Choose Image…", .french: "Choisir une image…",
            .german: "Bild auswählen…", .spanish: "Elegir imagen…", .arabic: "اختيار صورة…"
        ],
        .backdropColor: [
            .simplifiedChinese: "背景颜色", .traditionalChinese: "背景顏色", .japanese: "背景色",
            .korean: "배경 색상", .english: "Background Color", .french: "Couleur de fond",
            .german: "Hintergrundfarbe", .spanish: "Color de fondo", .arabic: "لون الخلفية"
        ],
        .allowWallpaper: [
            .simplifiedChinese: "允许读取…",
            .traditionalChinese: "允許讀取…",
            .japanese: "アクセスを許可…",
            .korean: "읽기 허용…",
            .english: "Allow Access…",
            .french: "Autoriser…",
            .german: "Zugriff erlauben…",
            .spanish: "Permitir acceso…",
            .arabic: "السماح بالوصول…"
        ],
        .wallpaperPermission: [
            .simplifiedChinese: "macOS 需要你允许 LaunchSpace 读取当前墙纸。只需选择这张图片，应用会记住授权。",
            .traditionalChinese: "macOS 需要你允許 LaunchSpace 讀取目前的桌布。選取這張圖片後，應用程式會記住授權。",
            .japanese: "現在の壁紙を読み込むには、画像を選択してアクセスを許可してください。許可は保存されます。",
            .korean: "현재 배경화면을 읽을 수 있도록 해당 이미지를 선택하세요. 접근 권한이 저장됩니다.",
            .english: "Select your current wallpaper to let LaunchSpace read it. Your permission will be remembered.",
            .french: "Sélectionnez votre fond d’écran pour autoriser sa lecture. Ce choix sera mémorisé.",
            .german: "Wähle dein aktuelles Hintergrundbild aus, um den Lesezugriff dauerhaft zu erlauben.",
            .spanish: "Elige tu fondo actual para permitir que LaunchSpace lo lea. Se recordará el permiso.",
            .arabic: "اختر خلفية سطح المكتب الحالية للسماح للتطبيق بقراءتها. سيتذكّر التطبيق هذا الإذن."
        ],
        .wallpaperGrantPrompt: [
            .simplifiedChinese: "请选择当前桌面墙纸「%@」。LaunchSpace 只会保存这张图片的只读授权。",
            .traditionalChinese: "請選取目前的桌布「%@」。LaunchSpace 只會儲存此圖片的唯讀授權。",
            .japanese: "現在の壁紙「%@」を選択してください。この画像の読み取り権限のみを保存します。",
            .korean: "현재 배경화면 “%@”을 선택하세요. 이 이미지의 읽기 전용 권한만 저장됩니다.",
            .english: "Select your current wallpaper “%@”. LaunchSpace will remember read-only access to this file.",
            .french: "Sélectionnez le fond d’écran actuel « %@ ». Seul un accès en lecture à ce fichier sera enregistré.",
            .german: "Wähle das aktuelle Hintergrundbild „%@“. LaunchSpace speichert nur den Lesezugriff für diese Datei.",
            .spanish: "Selecciona tu fondo actual «%@». LaunchSpace conservará el acceso de solo lectura a este archivo.",
            .arabic: "اختر خلفية سطح المكتب الحالية «%@». سيحفظ التطبيق إذن القراءة فقط لهذا الملف."
        ],
        .wallpaperGrantFailed: [
            .simplifiedChinese: "未能授权当前墙纸。请确认选择了「%@」，或用“选取图片”设置其他背景。",
            .traditionalChinese: "無法授權目前的桌布。請確認已選取「%@」，或用「選擇圖片」設定其他背景。",
            .japanese: "「%@」へのアクセスを許可できませんでした。ファイルを確認するか、別の画像を選択してください。",
            .korean: "“%@”에 접근할 수 없습니다. 현재 배경화면 파일을 확인하거나 다른 이미지를 선택하세요.",
            .english: "Couldn’t authorize the wallpaper. Select “%@” or use Choose Image to set another background.",
            .french: "Impossible d’autoriser la lecture. Sélectionnez « %@ » ou choisissez une autre image.",
            .german: "Der Zugriff ist fehlgeschlagen. Wähle „%@“ oder lege ein anderes Bild als Hintergrund fest.",
            .spanish: "No se pudo autorizar el acceso. Selecciona «%@» o elige otra imagen.",
            .arabic: "تعذّر منح الإذن. اختر «%@» أو اختر صورة أخرى للخلفية."
        ],
        .wallpaperUnavailable: [
            .simplifiedChinese: "无法读取这张墙纸，已暂用无背景毛玻璃。你可以手动选取图片。",
            .traditionalChinese: "無法讀取此背景圖片，暫時使用無背景的霧面玻璃。你可以手動選擇圖片。",
            .japanese: "壁紙を読み込めないため、背景なしのすりガラスを表示しています。画像を選択できます。",
            .korean: "배경화면을 읽을 수 없어 배경 없는 반투명 유리를 사용합니다. 이미지를 직접 선택할 수 있습니다.",
            .english: "This wallpaper is unavailable. Using frosted glass without a background until you choose an image.",
            .french: "Ce fond d’écran est indisponible. Le verre dépoli sans fond est utilisé en attendant votre sélection.",
            .german: "Das Hintergrundbild ist nicht verfügbar. Bis zur Bildauswahl wird Milchglas ohne Hintergrund verwendet.",
            .spanish: "No se pudo leer el fondo. Se usará vidrio esmerilado sin fondo hasta que elijas una imagen.",
            .arabic: "تعذّرت قراءة الخلفية. سيُستخدم الزجاج المصنفر بلا خلفية حتى تختار صورة."
        ],
        .wallpaperImportFailed: [
            .simplifiedChinese: "无法读取或保存这张图片，请换一张再试。",
            .traditionalChinese: "無法讀取或儲存這張圖片，請選擇其他圖片。",
            .japanese: "この画像を読み込めないか保存できません。別の画像を選択してください。",
            .korean: "이 이미지를 읽거나 저장할 수 없습니다. 다른 이미지를 선택하세요.",
            .english: "Couldn’t read or save this image. Try another one.",
            .french: "Impossible de lire ou d’enregistrer cette image. Choisissez-en une autre.",
            .german: "Das Bild konnte nicht gelesen oder gesichert werden. Wähle ein anderes Bild.",
            .spanish: "No se pudo leer o guardar la imagen. Prueba con otra.",
            .arabic: "تعذّرت قراءة هذه الصورة أو حفظها. جرّب صورة أخرى."
        ],
        .defaultBackdropColor: [
            .simplifiedChinese: "默认蓝色", .traditionalChinese: "預設藍色", .japanese: "デフォルトのブルー",
            .korean: "기본 파란색", .english: "Default Blue", .french: "Bleu par défaut",
            .german: "Standardblau", .spanish: "Azul predeterminado", .arabic: "الأزرق الافتراضي"
        ],
        .mintGreen: [
            .simplifiedChinese: "薄荷绿", .traditionalChinese: "薄荷綠", .japanese: "ミントグリーン", .korean: "민트 그린",
            .english: "Mint green", .french: "Vert menthe", .german: "Mintgrün", .spanish: "Verde menta", .arabic: "أخضر نعناعي"
        ],
        .lilac: [
            .simplifiedChinese: "丁香紫", .traditionalChinese: "丁香紫", .japanese: "ライラック", .korean: "라일락",
            .english: "Lilac", .french: "Lilas", .german: "Flieder", .spanish: "Lila", .arabic: "بنفسجي فاتح"
        ],
        .blushPink: [
            .simplifiedChinese: "浅玫瑰粉", .traditionalChinese: "淺玫瑰粉", .japanese: "ローズピンク", .korean: "로즈 핑크",
            .english: "Blush pink", .french: "Rose poudré", .german: "Zartrosa", .spanish: "Rosa palo", .arabic: "وردي فاتح"
        ],
        .apricot: [
            .simplifiedChinese: "杏色", .traditionalChinese: "杏色", .japanese: "アプリコット", .korean: "살구색",
            .english: "Apricot", .french: "Abricot", .german: "Apricot", .spanish: "Albaricoque", .arabic: "مشمشي"
        ],
        .pearlGray: [
            .simplifiedChinese: "珍珠灰", .traditionalChinese: "珍珠灰", .japanese: "パールグレー", .korean: "진주색 회색",
            .english: "Pearl gray", .french: "Gris perle", .german: "Perlgrau", .spanish: "Gris perla", .arabic: "رمادي لؤلؤي"
        ],
        .appearance: [
            .simplifiedChinese: "外观", .traditionalChinese: "外觀", .japanese: "外観", .korean: "모양",
            .english: "Appearance", .french: "Apparence", .german: "Erscheinungsbild", .spanish: "Apariencia", .arabic: "المظهر"
        ],
        .shortcuts: [
            .simplifiedChinese: "快捷键与手势", .traditionalChinese: "快捷鍵與手勢", .japanese: "ショートカットとジェスチャ", .korean: "단축키 및 제스처",
            .english: "Shortcuts & Gestures", .french: "Raccourcis et gestes", .german: "Kurzbefehle & Gesten", .spanish: "Atajos y gestos", .arabic: "الاختصارات والإيماءات"
        ],
        .layout: [
            .simplifiedChinese: "布局", .traditionalChinese: "佈局", .japanese: "レイアウト", .korean: "레이아웃",
            .english: "Layout", .french: "Disposition", .german: "Layout", .spanish: "Distribución", .arabic: "التخطيط"
        ],
        .about: [
            .simplifiedChinese: "关于", .traditionalChinese: "關於", .japanese: "このアプリについて", .korean: "정보",
            .english: "About", .french: "À propos", .german: "Über", .spanish: "Acerca de", .arabic: "حول"
        ],
        .theme: [
            .simplifiedChinese: "主题", .traditionalChinese: "主題", .japanese: "テーマ", .korean: "테마",
            .english: "Theme", .french: "Thème", .german: "Design", .spanish: "Tema", .arabic: "السمة"
        ],
        .themeSystem: [
            .simplifiedChinese: "跟随系统", .traditionalChinese: "跟隨系統", .japanese: "システム設定", .korean: "시스템 설정",
            .english: "System", .french: "Système", .german: "System", .spanish: "Sistema", .arabic: "النظام"
        ],
        .themeLight: [
            .simplifiedChinese: "浅色", .traditionalChinese: "淺色", .japanese: "ライト", .korean: "라이트",
            .english: "Light", .french: "Clair", .german: "Hell", .spanish: "Claro", .arabic: "فاتح"
        ],
        .themeDark: [
            .simplifiedChinese: "深色", .traditionalChinese: "深色", .japanese: "ダーク", .korean: "다크",
            .english: "Dark", .french: "Sombre", .german: "Dunkel", .spanish: "Oscuro", .arabic: "داكن"
        ],
        .language: [
            .simplifiedChinese: "语言", .traditionalChinese: "語言", .japanese: "言語", .korean: "언어",
            .english: "Language", .french: "Langue", .german: "Sprache", .spanish: "Idioma", .arabic: "اللغة"
        ],
        .languageSystem: [
            .simplifiedChinese: "跟随系统", .traditionalChinese: "跟隨系統", .japanese: "システムに従う", .korean: "시스템 설정 따르기",
            .english: "Follow System", .french: "Selon le système", .german: "Systemeinstellung", .spanish: "Usar el idioma del sistema", .arabic: "اتباع النظام"
        ],
        .launchAtLogin: [
            .simplifiedChinese: "开机启动", .traditionalChinese: "登入時啟動", .japanese: "ログイン時に起動", .korean: "로그인 시 실행",
            .english: "Launch at Login", .french: "Lancer à l’ouverture de session", .german: "Beim Anmelden starten", .spanish: "Abrir al iniciar sesión", .arabic: "التشغيل عند تسجيل الدخول"
        ],
        .showFrequentApps: [
            .simplifiedChinese: "显示常用应用", .traditionalChinese: "顯示常用應用程式",
            .japanese: "よく使うアプリを表示", .korean: "자주 사용하는 앱 표시",
            .english: "Show Frequently Used Apps", .french: "Afficher les apps souvent utilisées",
            .german: "Häufig verwendete Apps anzeigen", .spanish: "Mostrar apps de uso frecuente",
            .arabic: "إظهار التطبيقات شائعة الاستخدام"
        ],
        .showMenuBarIcon: [
            .simplifiedChinese: "在菜单栏中显示图标", .traditionalChinese: "在選單列中顯示圖示", .japanese: "メニューバーにアイコンを表示", .korean: "메뉴 막대에 아이콘 표시",
            .english: "Show Icon in Menu Bar", .french: "Afficher l’icône dans la barre des menus", .german: "Symbol in der Menüleiste anzeigen", .spanish: "Mostrar el icono en la barra de menús", .arabic: "إظهار الأيقونة في شريط القوائم"
        ],
        .backgroundMode: [
            .simplifiedChinese: "后台运行", .traditionalChinese: "在背景執行", .japanese: "バックグラウンドで実行", .korean: "백그라운드에서 실행",
            .english: "Run in Background", .french: "Exécuter en arrière-plan", .german: "Im Hintergrund ausführen", .spanish: "Ejecutar en segundo plano", .arabic: "التشغيل في الخلفية"
        ],
        .backgroundModeHint: [
            .simplifiedChinese: "隐藏程序坞中的运行指示点和 ⌘Tab 中的图标。首次开启时自动加入程序坞。",
            .traditionalChinese: "隱藏 Dock 的執行指示點和 ⌘Tab 中的圖示。首次啟用時會自動將 LaunchSpace 加入 Dock。",
            .japanese: "Dock の起動中の印と ⌘Tab のアイコンを非表示にします。初回のみ LaunchSpace を Dock に自動追加します。",
            .korean: "Dock의 실행 표시와 ⌘Tab의 아이콘을 숨깁니다. 처음 켤 때 LaunchSpace를 Dock에 자동으로 추가합니다.",
            .english: "Hides the Dock running indicator and the icon in ⌘Tab. Adds LaunchSpace to the Dock on first use.",
            .french: "Masque le point du Dock et l’icône dans ⌘Tab. À la première activation, LaunchSpace est ajouté au Dock.",
            .german: "Blendet den Punkt im Dock und das Symbol in ⌘Tab aus. Beim ersten Aktivieren wird LaunchSpace zum Dock hinzugefügt.",
            .spanish: "Oculta el indicador de actividad del Dock y el icono de ⌘Tab. Al activar esta opción por primera vez, se añade LaunchSpace al Dock.",
            .arabic: "يخفي مؤشر التشغيل في Dock والأيقونة في ⌘Tab. يُضاف LaunchSpace إلى Dock تلقائيًا عند التفعيل لأول مرة."
        ],
        .addToDock: [
            .simplifiedChinese: "添加到程序坞",
            .traditionalChinese: "加入 Dock",
            .japanese: "Dock に追加",
            .korean: "Dock에 추가",
            .english: "Add to Dock",
            .french: "Ajouter au Dock",
            .german: "Zum Dock hinzufügen",
            .spanish: "Añadir al Dock",
            .arabic: "إضافة إلى Dock"
        ],
        .addedToDock: [
            .simplifiedChinese: "已添加到程序坞",
            .traditionalChinese: "已加入 Dock",
            .japanese: "Dock に追加済み",
            .korean: "Dock에 추가됨",
            .english: "Added to Dock",
            .french: "Ajouté au Dock",
            .german: "Zum Dock hinzugefügt",
            .spanish: "Añadido al Dock",
            .arabic: "تمت الإضافة إلى Dock"
        ],
        .otherDockCopy: [
            .simplifiedChinese: "程序坞中的图标指向另一个 LaunchSpace。",
            .traditionalChinese: "Dock 中的圖示指向另一個 LaunchSpace。",
            .japanese: "Dock には別の LaunchSpace が登録されています。",
            .korean: "Dock에 다른 LaunchSpace가 추가되어 있습니다.",
            .english: "The Dock icon opens a different copy of LaunchSpace.",
            .french: "L’icône du Dock ouvre une autre copie de LaunchSpace.",
            .german: "Das Dock-Symbol öffnet eine andere Kopie von LaunchSpace.",
            .spanish: "El icono del Dock abre otra copia de LaunchSpace.",
            .arabic: "تفتح أيقونة Dock نسخة أخرى من LaunchSpace."
        ],
        .replaceDockCopy: [
            .simplifiedChinese: "改用当前版本",
            .traditionalChinese: "改用目前版本",
            .japanese: "このバージョンを使用",
            .korean: "현재 버전 사용",
            .english: "Use This Copy",
            .french: "Utiliser cette copie",
            .german: "Diese Kopie verwenden",
            .spanish: "Usar esta copia",
            .arabic: "استخدام هذه النسخة"
        ],
        .dockInstallHint: [
            .simplifiedChinese: "请先将 LaunchSpace 移到「应用程序」，再从那里打开。",
            .traditionalChinese: "請先將 LaunchSpace 移到「應用程式」，再從該處開啟。",
            .japanese: "LaunchSpace を「アプリケーション」に移動し、そこから開いてください。",
            .korean: "LaunchSpace를 응용 프로그램 폴더로 이동한 후 그곳에서 여세요.",
            .english: "Move LaunchSpace to Applications and open it from there.",
            .french: "Déplacez LaunchSpace dans Applications, puis ouvrez-le depuis ce dossier.",
            .german: "Verschiebe LaunchSpace in „Programme“ und öffne es von dort.",
            .spanish: "Mueve LaunchSpace a Aplicaciones y ábrelo desde allí.",
            .arabic: "انقل LaunchSpace إلى مجلد التطبيقات وافتحه من هناك."
        ],
        .dockManualHint: [
            .simplifiedChinese: "若图标未显示，请从 Finder 将 LaunchSpace 拖到程序坞。",
            .traditionalChinese: "若無法自動加入，請從 Finder 將 LaunchSpace 拖到 Dock。",
            .japanese: "自動追加できない場合は、Finder から LaunchSpace を Dock にドラッグしてください。",
            .korean: "자동으로 추가되지 않으면 Finder에서 LaunchSpace를 Dock으로 드래그하세요.",
            .english: "If the icon is missing, drag LaunchSpace from Finder to the Dock.",
            .french: "Si l’icône manque, faites glisser LaunchSpace du Finder vers le Dock.",
            .german: "Falls das Symbol fehlt, ziehe LaunchSpace aus dem Finder ins Dock.",
            .spanish: "Si falta el icono, arrastra LaunchSpace desde el Finder al Dock.",
            .arabic: "إذا لم تظهر الأيقونة، فاسحب LaunchSpace من فايندر إلى Dock."
        ],
        .launchAtLoginRequiresApproval: [
            .simplifiedChinese: "需要在系统设置中允许 LaunchSpace", .traditionalChinese: "需要在系統設定中允許 LaunchSpace", .japanese: "システム設定で LaunchSpace の許可が必要です", .korean: "시스템 설정에서 LaunchSpace를 허용해야 합니다",
            .english: "Allow LaunchSpace in System Settings", .french: "Autorisez LaunchSpace dans Réglages Système", .german: "LaunchSpace in den Systemeinstellungen erlauben", .spanish: "Permite que LaunchSpace se abra en Ajustes del Sistema", .arabic: "اسمح لـ LaunchSpace في إعدادات النظام"
        ],
        .launchAtLoginUnavailable: [
            .simplifiedChinese: "暂时无法更改登录项", .traditionalChinese: "暫時無法更改登入項目", .japanese: "ログイン項目を変更できません", .korean: "로그인 항목을 변경할 수 없음",
            .english: "Unable to change the login item", .french: "Impossible de modifier l’élément d’ouverture", .german: "Anmeldeobjekt konnte nicht geändert werden", .spanish: "No se ha podido modificar el ítem de inicio", .arabic: "تعذر تغيير عنصر تسجيل الدخول"
        ],
        .openLoginItemsSettings: [
            .simplifiedChinese: "打开登录项设置", .traditionalChinese: "打開登入項目設定", .japanese: "ログイン項目設定を開く", .korean: "로그인 항목 설정 열기",
            .english: "Open Login Items Settings", .french: "Ouvrir les éléments d’ouverture", .german: "Anmeldeobjekte öffnen", .spanish: "Abrir los ajustes de ítems de inicio", .arabic: "فتح إعدادات عناصر تسجيل الدخول"
        ],
        .toggleLauncher: [
            .simplifiedChinese: "显示或隐藏 LaunchSpace", .traditionalChinese: "顯示或隱藏 LaunchSpace", .japanese: "LaunchSpace の表示／非表示", .korean: "LaunchSpace 표시 또는 가리기",
            .english: "Show or hide LaunchSpace", .french: "Afficher ou masquer LaunchSpace", .german: "LaunchSpace ein- oder ausblenden", .spanish: "Mostrar u ocultar LaunchSpace", .arabic: "إظهار LaunchSpace أو إخفاؤه"
        ],
        .restoreShortcut: [
            .simplifiedChinese: "恢复默认快捷键 ⌘F4", .traditionalChinese: "回復預設快速鍵 ⌘F4", .japanese: "デフォルトの ⌘F4 に戻す", .korean: "기본 단축키 ⌘F4 복원",
            .english: "Restore default shortcut ⌘F4", .french: "Rétablir le raccourci par défaut ⌘F4", .german: "Standardkurzbefehl ⌘F4 wiederherstellen", .spanish: "Restablecer el atajo predeterminado ⌘F4", .arabic: "استعادة الاختصار الافتراضي ⌘F4"
        ],
        .previousPage: [
            .simplifiedChinese: "上一页", .traditionalChinese: "上一頁", .japanese: "前のページ", .korean: "이전 페이지",
            .english: "Previous page", .french: "Page précédente", .german: "Vorherige Seite", .spanish: "Página anterior", .arabic: "الصفحة السابقة"
        ],
        .nextPage: [
            .simplifiedChinese: "下一页", .traditionalChinese: "下一頁", .japanese: "次のページ", .korean: "다음 페이지",
            .english: "Next page", .french: "Page suivante", .german: "Nächste Seite", .spanish: "Página siguiente", .arabic: "الصفحة التالية"
        ],
        .jumpToTop: [
            .simplifiedChinese: "到顶部", .traditionalChinese: "到頂端", .japanese: "先頭へ", .korean: "맨 위로",
            .english: "Top", .french: "En haut", .german: "Nach oben", .spanish: "Al inicio", .arabic: "إلى الأعلى"
        ],
        .jumpToBottom: [
            .simplifiedChinese: "到底部", .traditionalChinese: "到底端", .japanese: "末尾へ", .korean: "맨 아래로",
            .english: "Bottom", .french: "En bas", .german: "Nach unten", .spanish: "Al final", .arabic: "إلى الأسفل"
        ],
        .recordShortcut: [
            .simplifiedChinese: "录制快捷键", .traditionalChinese: "錄製快捷鍵", .japanese: "ショートカットを記録", .korean: "단축키 기록",
            .english: "Record Shortcut", .french: "Enregistrer le raccourci", .german: "Kurzbefehl aufnehmen", .spanish: "Grabar atajo", .arabic: "تسجيل الاختصار"
        ],
        .recordingShortcut: [
            .simplifiedChinese: "请按快捷键…", .traditionalChinese: "請按快捷鍵…", .japanese: "キーを押してください…", .korean: "단축키를 누르십시오…",
            .english: "Press shortcut…", .french: "Appuyez sur le raccourci…", .german: "Kurzbefehl drücken…", .spanish: "Pulsa el atajo…", .arabic: "اضغط الاختصار…"
        ],
        .shortcutConflictWarning: [
            .simplifiedChinese: "该组合通常已被 macOS 或其他应用使用；如果没有响应，请选择其他快捷键。", .traditionalChinese: "此組合通常已被 macOS 或其他 App 使用；若沒有回應，請選擇其他快速鍵。", .japanese: "この組み合わせは macOS または別のアプリで使用されている可能性があります。反応しない場合は別のショートカットを選択してください。", .korean: "이 조합은 macOS 또는 다른 앱에서 사용 중일 수 있습니다. 동작하지 않으면 다른 단축키를 선택하십시오.",
            .english: "macOS or another app may already use this combination. Choose another shortcut if it does not respond.", .french: "macOS ou une autre app utilise peut-être déjà cette combinaison. Choisissez un autre raccourci s’il ne répond pas.", .german: "Diese Kombination wird möglicherweise bereits von macOS oder einer anderen App verwendet. Wähle einen anderen Kurzbefehl, falls er nicht reagiert.", .spanish: "Es posible que macOS u otra app ya utilicen esta combinación. Si no funciona, elige otro atajo.", .arabic: "قد يستخدم macOS أو تطبيق آخر هذه المجموعة بالفعل. اختر اختصارًا آخر إذا لم يستجب."
        ],
        .shortcutRequirement: [
            .simplifiedChinese: "普通按键需要至少一个修饰键；功能键可单独使用。按 Delete 清除，Esc 取消。", .traditionalChinese: "一般按鍵需要至少一個修飾鍵；功能鍵可單獨使用。按 Delete 清除，Esc 取消。", .japanese: "通常のキーには修飾キーが必要です。ファンクションキーは単独で使えます。Delete で消去、Esc で取消します。", .korean: "일반 키에는 보조 키가 필요합니다. 기능 키는 단독으로 사용할 수 있습니다. Delete로 지우고 Esc로 취소합니다.",
            .english: "Regular keys require a modifier; function keys may be used alone. Delete clears and Escape cancels.", .french: "Les touches ordinaires exigent un modificateur ; les touches de fonction peuvent être utilisées seules. Suppr efface et Échap annule.", .german: "Normale Tasten benötigen eine Zusatztaste; Funktionstasten können allein verwendet werden. Löschen entfernt, Escape bricht ab.", .spanish: "Las teclas normales requieren una tecla modificadora. Las de función se pueden usar solas. Pulsa Suprimir para borrar o Esc para cancelar.", .arabic: "تتطلب المفاتيح العادية مفتاح تعديل، ويمكن استخدام مفاتيح الوظائف منفردة. يحذف Delete الاختصار ويلغي Escape التسجيل."
        ],
        .shortcutRegistrationUnavailable: [
            .simplifiedChinese: "无法注册该快捷键，请选择其他组合。", .traditionalChinese: "無法註冊此快速鍵，請選擇其他組合。", .japanese: "このショートカットを登録できません。別の組み合わせを選択してください。", .korean: "이 단축키를 등록할 수 없습니다. 다른 조합을 선택하십시오.",
            .english: "This shortcut could not be registered. Choose another combination.", .french: "Ce raccourci n’a pas pu être enregistré. Choisissez une autre combinaison.", .german: "Dieser Kurzbefehl konnte nicht registriert werden. Wähle eine andere Kombination.", .spanish: "No se ha podido registrar este atajo. Elige otra combinación.", .arabic: "تعذر تسجيل هذا الاختصار. اختر مجموعة أخرى."
        ],
        .pageNavigationShortcut: [
            .simplifiedChinese: "切换页面", .traditionalChinese: "切換頁面", .japanese: "ページを切り替える", .korean: "페이지 전환",
            .english: "Switch pages", .french: "Changer de page", .german: "Seiten wechseln", .spanish: "Cambiar de página", .arabic: "التبديل بين الصفحات"
        ],
        .trackpadGesture: [
            .simplifiedChinese: "触控板手势", .traditionalChinese: "觸控式軌跡板手勢", .japanese: "トラックパッドジェスチャ", .korean: "트랙패드 제스처",
            .english: "Trackpad Gesture", .french: "Geste du trackpad", .german: "Trackpad-Geste", .spanish: "Gesto del trackpad", .arabic: "إيماءة لوحة التعقب"
        ],
        .trackpadOff: [
            .simplifiedChinese: "关闭", .traditionalChinese: "關閉", .japanese: "オフ", .korean: "끔",
            .english: "Off", .french: "Désactivé", .german: "Aus", .spanish: "Desactivado", .arabic: "إيقاف"
        ],
        .trackpadThumbThreeFingers: [
            .simplifiedChinese: "拇指与三指", .traditionalChinese: "拇指與三指", .japanese: "親指 + ほかの3本指", .korean: "엄지 + 다른 세 손가락",
            .english: "Thumb + Three Fingers", .french: "Pouce + trois doigts", .german: "Daumen + drei Finger", .spanish: "Pulgar y tres dedos", .arabic: "الإبهام + ثلاثة أصابع أخرى"
        ],
        .trackpadThumbFourFingers: [
            .simplifiedChinese: "拇指与四指", .traditionalChinese: "拇指與四指", .japanese: "親指 + ほかの4本指", .korean: "엄지 + 다른 네 손가락",
            .english: "Thumb + Four Fingers", .french: "Pouce + quatre doigts", .german: "Daumen + vier Finger", .spanish: "Pulgar y cuatro dedos", .arabic: "الإبهام + أربعة أصابع أخرى"
        ],
        .trackpadThumbTwoFingers: [
            .simplifiedChinese: "拇指与两指",
            .traditionalChinese: "拇指與兩指",
            .japanese: "親指 + ほかの2本指",
            .korean: "엄지 + 다른 두 손가락",
            .english: "Thumb + Two Fingers",
            .french: "Pouce + deux doigts",
            .german: "Daumen + zwei Finger",
            .spanish: "Pulgar y dos dedos",
            .arabic: "الإبهام وإصبعان"
        ],
        .hotCorner: [
            .simplifiedChinese: "触发角",
            .traditionalChinese: "熱點角落",
            .japanese: "ホットコーナー",
            .korean: "핫 코너",
            .english: "Hot Corner",
            .french: "Coin actif",
            .german: "Aktive Ecke",
            .spanish: "Esquina activa",
            .arabic: "زاوية نشطة"
        ],
        .hotCornerHint: [
            .simplifiedChinese: "将指针移到所选角落并稍作停留即可打开启动台，移开后再次停留即可收起。",
            .traditionalChinese: "將指標移至所選角落並稍作停留即可開啟啟動台，移開後再次停留即可收起。",
            .japanese: "選択した画面の隅にポインタを少し置くと開きます。一度離して同じ隅に戻すと閉じます。",
            .korean: "선택한 화면 모서리에 포인터를 잠시 두면 열립니다. 포인터를 옮겼다가 다시 모서리에 두면 닫힙니다.",
            .english: "Pause in the selected corner of any display to open LaunchSpace. Move away and pause there again to hide it.",
            .french: "Laissez le pointeur dans le coin choisi d’un écran pour ouvrir LaunchSpace. Éloignez-le puis revenez dans ce coin pour masquer LaunchSpace.",
            .german: "Halte den Zeiger kurz in der gewählten Bildschirmecke, um LaunchSpace zu öffnen. Bewege ihn weg und wieder zurück, um LaunchSpace auszublenden.",
            .spanish: "Deja el puntero un momento en la esquina elegida de cualquier pantalla para abrir LaunchSpace. Aléjalo y vuelve a esa esquina para ocultarlo.",
            .arabic: "أبقِ المؤشر لحظة في الزاوية المحددة لأي شاشة لفتح LaunchSpace. أبعده ثم أعده إلى الزاوية للحظة لإخفاء LaunchSpace."
        ],
        .topLeft: [
            .simplifiedChinese: "左上角",
            .traditionalChinese: "左上角",
            .japanese: "左上",
            .korean: "왼쪽 상단",
            .english: "Top Left",
            .french: "En haut à gauche",
            .german: "Oben links",
            .spanish: "Superior izquierda",
            .arabic: "أعلى اليسار"
        ],
        .topRight: [
            .simplifiedChinese: "右上角",
            .traditionalChinese: "右上角",
            .japanese: "右上",
            .korean: "오른쪽 상단",
            .english: "Top Right",
            .french: "En haut à droite",
            .german: "Oben rechts",
            .spanish: "Superior derecha",
            .arabic: "أعلى اليمين"
        ],
        .bottomLeft: [
            .simplifiedChinese: "左下角",
            .traditionalChinese: "左下角",
            .japanese: "左下",
            .korean: "왼쪽 하단",
            .english: "Bottom Left",
            .french: "En bas à gauche",
            .german: "Unten links",
            .spanish: "Inferior izquierda",
            .arabic: "أسفل اليسار"
        ],
        .bottomRight: [
            .simplifiedChinese: "右下角",
            .traditionalChinese: "右下角",
            .japanese: "右下",
            .korean: "오른쪽 하단",
            .english: "Bottom Right",
            .french: "En bas à droite",
            .german: "Unten rechts",
            .spanish: "Inferior derecha",
            .arabic: "أسفل اليمين"
        ],
        .showDockBadges: [
            .simplifiedChinese: "显示程序坞角标",
            .traditionalChinese: "顯示 Dock 標記",
            .japanese: "Dock のバッジを表示",
            .korean: "Dock 배지 표시",
            .english: "Show Dock Badges",
            .french: "Afficher les pastilles du Dock",
            .german: "Dock-Kennzeichen anzeigen",
            .spanish: "Mostrar globos del Dock",
            .arabic: "إظهار شارات Dock"
        ],
        .dockBadgeHint: [
            .simplifiedChinese: "需要辅助功能权限。仅同步程序坞角标，不读取通知内容。",
            .traditionalChinese: "需要輔助使用權限。僅同步 Dock 中 App 的標記，不讀取通知內容。",
            .japanese: "アクセシビリティの許可が必要です。Dock のバッジのみを同期し、通知の内容は読みません。",
            .korean: "손쉬운 사용 권한이 필요합니다. Dock 배지만 동기화하며 알림 내용은 읽지 않습니다.",
            .english: "Requires Accessibility access. Only Dock badges are mirrored. Notification contents are never read.",
            .french: "Nécessite l’accès à Accessibilité. Seules les pastilles du Dock sont reprises, sans lire les notifications.",
            .german: "Benötigt Zugriff auf Bedienungshilfen. Nur Dock-Kennzeichen werden übernommen. Mitteilungen werden nicht gelesen.",
            .spanish: "Requiere acceso a Accesibilidad. Solo se copian los globos del Dock. No se leen las notificaciones.",
            .arabic: "يتطلب إذن تسهيلات الاستخدام. تتم مزامنة شارات Dock فقط دون قراءة محتوى الإشعارات."
        ],
        .badgePermission: [
            .simplifiedChinese: "打开辅助功能设置",
            .traditionalChinese: "打開輔助使用設定",
            .japanese: "アクセシビリティ設定を開く",
            .korean: "손쉬운 사용 설정 열기",
            .english: "Open Accessibility Settings",
            .french: "Ouvrir les réglages d’accessibilité",
            .german: "Bedienungshilfen öffnen",
            .spanish: "Abrir ajustes de accesibilidad",
            .arabic: "فتح إعدادات تسهيلات الاستخدام"
        ],
        .badgeUnavailable: [
            .simplifiedChinese: "暂时无法读取程序坞角标",
            .traditionalChinese: "暫時無法讀取 Dock 標記",
            .japanese: "Dock のバッジを取得できません",
            .korean: "Dock 배지를 읽을 수 없습니다",
            .english: "Dock badges are unavailable",
            .french: "Pastilles du Dock indisponibles",
            .german: "Dock-Kennzeichen nicht verfügbar",
            .spanish: "Globos del Dock no disponibles",
            .arabic: "شارات Dock غير متاحة"
        ],
        .trackpadPinchBehavior: [
            .simplifiedChinese: "捏合手指打开启动台，张开手指收起。抬手前反向滑动即可取消。",
            .traditionalChinese: "向內捏合開啟，向外張開收起。放開前反向滑動可取消。",
            .japanese: "ピンチインで開き、ピンチアウトで閉じます。指を離す前に戻すとキャンセルできます。",
            .korean: "오므리면 열리고 펼치면 닫힙니다. 손을 떼기 전에 반대로 움직이면 취소됩니다.",
            .english: "Pinch to open or spread to close. Reverse before lifting to cancel.",
            .french: "Pincez pour ouvrir, écartez pour fermer. Inversez le geste avant de lever les doigts pour annuler.",
            .german: "Zum Öffnen zusammenziehen, zum Schließen spreizen. Zum Abbrechen vor dem Loslassen umkehren.",
            .spanish: "Pellizca para abrir y separa los dedos para cerrar. Invierte el gesto antes de soltarlos para cancelar.",
            .arabic: "ضم أصابعك للفتح وباعد بينها للإغلاق. اعكس الحركة قبل رفع أصابعك للإلغاء."
        ],
        .trackpadReady: [
            .simplifiedChinese: "手势监听已启用", .traditionalChinese: "手勢監聽已啟用", .japanese: "ジェスチャ監視は有効です", .korean: "제스처 모니터링이 활성화됨",
            .english: "Gesture monitoring is active", .french: "La détection des gestes est active", .german: "Gestenerkennung ist aktiv", .spanish: "Detección de gestos activa", .arabic: "مراقبة الإيماءات نشطة"
        ],
        .trackpadReceiving: [
            .simplifiedChinese: "已收到触控板输入", .traditionalChinese: "已收到觸控式軌跡板輸入", .japanese: "トラックパッドの入力を検出しました", .korean: "트랙패드 입력 감지됨",
            .english: "Trackpad input detected", .french: "Entrée du trackpad détectée", .german: "Trackpad-Eingabe erkannt", .spanish: "Entrada del trackpad detectada", .arabic: "تم رصد إدخال من لوحة التعقب"
        ],
        .trackpadUnavailable: [
            .simplifiedChinese: "当前设备或系统不支持全局触控板手势", .traditionalChinese: "目前裝置或系統不支援全域觸控式軌跡板手勢", .japanese: "このデバイスまたはシステムでは利用できません", .korean: "이 기기에서는 전역 트랙패드 제스처를 사용할 수 없음",
            .english: "Global trackpad gestures are unavailable on this device", .french: "Les gestes globaux du trackpad ne sont pas disponibles", .german: "Globale Trackpad-Gesten sind nicht verfügbar", .spanish: "Este dispositivo no admite gestos globales del trackpad", .arabic: "إيماءات لوحة التعقب العامة غير متاحة"
        ],
        .trackpadPrivateAPIHint: [
            .simplifiedChinese: "请使用 Mac 内置触控板或妙控板。手势依赖系统未公开的接口，更新 macOS 后可能需要重新适配。若手势不可用，可用上方设置的快捷键打开或收起启动台。",
            .traditionalChinese: "請使用 Mac 內建觸控式軌跡板或巧控板。手勢使用未公開的系統介面，更新 macOS 後可能需要重新調整。若無法使用手勢，可用上方設定的快速鍵開啟或收起啟動台。",
            .japanese: "Mac の内蔵トラックパッドまたは Magic Trackpad をお使いください。非公開のシステム機能を使うため、macOS の更新後に再調整が必要な場合があります。ジェスチャが使えないときは、上で設定したショートカットで開閉できます。",
            .korean: "Mac 내장 트랙패드 또는 Magic Trackpad를 사용하세요. 비공개 시스템 인터페이스를 사용하므로 macOS 업데이트 후 조정이 필요할 수 있습니다. 제스처를 사용할 수 없으면 위에서 설정한 단축키로 런처를 열고 닫을 수 있습니다.",
            .english: "Use a built-in Mac trackpad or Magic Trackpad. Gestures rely on an undocumented interface that may change after a macOS update. If gestures are unavailable, use the shortcut set above to show or hide the launcher.",
            .french: "Utilisez le trackpad intégré du Mac ou un Magic Trackpad. Les gestes dépendent d’une interface non documentée qui peut changer après une mise à jour de macOS. Si les gestes sont indisponibles, utilisez le raccourci défini plus haut pour afficher ou masquer le lanceur.",
            .german: "Verwende das integrierte Mac-Trackpad oder ein Magic Trackpad. Die Gesten nutzen eine undokumentierte Schnittstelle, die sich nach einem macOS-Update ändern kann. Falls Gesten nicht verfügbar sind, kannst du den Launcher mit dem oben festgelegten Kurzbefehl ein- und ausblenden.",
            .spanish: "Usa el trackpad integrado del Mac o un Magic Trackpad. Los gestos dependen de una interfaz no documentada que puede cambiar al actualizar macOS. Si no están disponibles, usa el atajo configurado arriba para mostrar u ocultar el lanzador.",
            .arabic: "استخدم لوحة التعقب المدمجة في Mac أو Magic Trackpad. تعتمد الإيماءات على واجهة غير موثقة قد تتغير بعد تحديث macOS. إذا تعذر استخدام الإيماءات، فاستخدم الاختصار المحدد أعلاه لإظهار المشغّل أو إخفائه."
        ],
        .systemAppsGestureConflictMessage: [
            .simplifiedChinese: "macOS 的“显示桌面”也在使用当前捏合手势。为避免同时打开两个启动器，LaunchSpace 已暂停该手势。请进入系统设置 > 触控板 > 更多手势，关闭“显示桌面”；旧版系统可能显示为 Launchpad 或 App。", .traditionalChinese: "macOS 的「顯示桌面」也在使用目前的捏合手勢。為避免同時開啟兩個啟動器，LaunchSpace 已暫停此手勢。請前往系統設定 > 觸控式軌跡板 > 更多手勢，關閉「顯示桌面」；舊版系統可能顯示為 Launchpad 或 App。", .japanese: "macOS の「デスクトップを表示」も現在のピンチジェスチャを使用しています。2つのランチャーが同時に開かないよう、LaunchSpace はこのジェスチャを一時停止しました。「システム設定」>「トラックパッド」>「その他のジェスチャ」で「デスクトップを表示」をオフにしてください。旧バージョンでは Launchpad または Apps と表示される場合があります。", .korean: "macOS의 ‘데스크탑 보기’도 현재 오므리기 제스처를 사용합니다. 두 런처가 동시에 열리지 않도록 LaunchSpace가 이 제스처를 일시 중지했습니다. 시스템 설정 > 트랙패드 > 추가 제스처에서 ‘데스크탑 보기’를 끄십시오. 이전 버전에서는 Launchpad 또는 앱으로 표시될 수 있습니다.",
            .english: "macOS Show Desktop also uses the selected pinch gesture. LaunchSpace has paused it to prevent both launchers opening together. Go to System Settings > Trackpad > More Gestures and turn off Show Desktop. Older versions may label it Launchpad or Apps.", .french: "Afficher le bureau de macOS utilise aussi le geste de pincement sélectionné. LaunchSpace l’a suspendu pour éviter l’ouverture simultanée des deux lanceurs. Ouvrez Réglages Système > Trackpad > Plus de gestes et désactivez Afficher le bureau. Les anciennes versions peuvent l’intituler Launchpad ou Apps.", .german: "„Schreibtisch anzeigen“ in macOS verwendet ebenfalls die gewählte Pinch-Geste. LaunchSpace hat sie pausiert, damit nicht beide Launcher zugleich geöffnet werden. Öffne Systemeinstellungen > Trackpad > Weitere Gesten und deaktiviere „Schreibtisch anzeigen“. Ältere Versionen nennen die Option möglicherweise Launchpad oder Apps.", .spanish: "«Mostrar escritorio» usa el mismo gesto. LaunchSpace ha pausado la detección para evitar que se activen ambas acciones. Desactiva «Mostrar escritorio» en Ajustes del Sistema > Trackpad > Más gestos. En versiones anteriores puede llamarse «Launchpad» o «Apps».", .arabic: "يستخدم «إظهار سطح المكتب» في macOS إيماءة الضم المحددة أيضًا. أوقف LaunchSpace هذه الإيماءة مؤقتًا لمنع فتح المشغلين معًا. انتقل إلى إعدادات النظام > لوحة التعقب > المزيد من الإيماءات وأوقف «إظهار سطح المكتب». قد تسميها الإصدارات الأقدم Launchpad أو التطبيقات."
        ],
        .openTrackpadSettings: [
            .simplifiedChinese: "打开触控板设置", .traditionalChinese: "打開觸控式軌跡板設定", .japanese: "トラックパッド設定を開く", .korean: "트랙패드 설정 열기",
            .english: "Open Trackpad Settings", .french: "Ouvrir les réglages du trackpad", .german: "Trackpad-Einstellungen öffnen", .spanish: "Abrir los ajustes del trackpad", .arabic: "فتح إعدادات لوحة التعقب"
        ],
        .refreshApplications: [
            .simplifiedChinese: "重新扫描应用", .traditionalChinese: "重新掃描 App", .japanese: "アプリを再スキャン", .korean: "앱 다시 스캔",
            .english: "Rescan Applications", .french: "Analyser à nouveau les applications", .german: "Apps erneut scannen", .spanish: "Volver a buscar aplicaciones", .arabic: "إعادة فحص التطبيقات"
        ],
        .resetLayout: [
            .simplifiedChinese: "恢复默认布局", .traditionalChinese: "回復預設佈局", .japanese: "レイアウトをリセット", .korean: "기본 레이아웃 복원",
            .english: "Restore Default Layout", .french: "Rétablir la disposition", .german: "Standardlayout wiederherstellen", .spanish: "Restaurar la distribución original", .arabic: "استعادة التخطيط الافتراضي"
        ],
        .resetLayoutTitle: [
            .simplifiedChinese: "恢复默认布局？", .traditionalChinese: "回復預設佈局？", .japanese: "レイアウトをリセットしますか？", .korean: "기본 레이아웃으로 복원할까요?",
            .english: "Restore Default Layout?", .french: "Rétablir la disposition ?", .german: "Standardlayout wiederherstellen?", .spanish: "¿Restaurar la distribución original?", .arabic: "استعادة التخطيط الافتراضي؟"
        ],
        .resetLayoutMessage: [
            .simplifiedChinese: "页面顺序、文件夹、隐藏项目和自定义位置都会被重新生成。此操作不会卸载任何应用。", .traditionalChinese: "頁面順序、資料夾、隱藏項目和自訂位置都會重新產生。此操作不會解除安裝任何 App。", .japanese: "ページ順、フォルダ、非表示項目、カスタム位置が再生成されます。アプリは削除されません。", .korean: "페이지 순서, 폴더, 숨긴 항목 및 사용자 지정 위치가 다시 생성됩니다. 앱은 제거되지 않습니다.",
            .english: "Page order, folders, hidden items, and custom positions will be regenerated. No applications are uninstalled.", .french: "L’ordre des pages, les dossiers, les éléments masqués et les positions seront régénérés. Aucune application ne sera désinstallée.", .german: "Seitenfolge, Ordner, ausgeblendete Elemente und eigene Positionen werden neu erstellt. Es werden keine Apps deinstalliert.", .spanish: "Se restablecerán el orden de las páginas, las carpetas, los elementos ocultos y las posiciones personalizadas. No se desinstalará ninguna app.", .arabic: "ستتم إعادة إنشاء ترتيب الصفحات والمجلدات والعناصر المخفية والمواضع المخصصة. لن تتم إزالة أي تطبيق."
        ],
        .operationComplete: [
            .simplifiedChinese: "操作已完成", .traditionalChinese: "操作已完成", .japanese: "操作が完了しました", .korean: "작업 완료",
            .english: "Operation completed", .french: "Opération terminée", .german: "Vorgang abgeschlossen", .spanish: "Operación completada", .arabic: "اكتملت العملية"
        ],
        .applicationVersion: [
            .simplifiedChinese: "版本", .traditionalChinese: "版本", .japanese: "バージョン", .korean: "버전",
            .english: "Version", .french: "Version", .german: "Version", .spanish: "Versión", .arabic: "الإصدار"
        ],
        .dataAndPrivacy: [
            .simplifiedChinese: "数据与隐私", .traditionalChinese: "資料與隱私", .japanese: "データとプライバシー", .korean: "데이터 및 개인정보 보호",
            .english: "Data & Privacy", .french: "Données et confidentialité", .german: "Daten und Datenschutz",
            .spanish: "Datos y privacidad", .arabic: "البيانات والخصوصية"
        ],
        .privacyPolicy: [
            .simplifiedChinese: "隐私政策", .traditionalChinese: "隱私權政策", .japanese: "プライバシーポリシー", .korean: "개인정보 처리방침",
            .english: "Privacy Policy", .french: "Politique de confidentialité", .german: "Datenschutzerklärung",
            .spanish: "Política de privacidad", .arabic: "سياسة الخصوصية"
        ],
        .openOrbitPad: [
            .simplifiedChinese: "打开 LaunchSpace", .traditionalChinese: "打開 LaunchSpace", .japanese: "LaunchSpace を開く", .korean: "LaunchSpace 열기",
            .english: "Open LaunchSpace", .french: "Ouvrir LaunchSpace", .german: "LaunchSpace öffnen", .spanish: "Abrir LaunchSpace", .arabic: "فتح LaunchSpace"
        ],
        .dismissLauncher: [
            .simplifiedChinese: "收起启动台", .traditionalChinese: "收起啟動台", .japanese: "ランチャーを隠す", .korean: "런처 가리기",
            .english: "Hide Launcher", .french: "Masquer le lanceur", .german: "Starter ausblenden",
            .spanish: "Ocultar el lanzador", .arabic: "إخفاء المشغّل"
        ],
        .quit: [
            .simplifiedChinese: "退出", .traditionalChinese: "結束", .japanese: "終了", .korean: "종료",
            .english: "Quit", .french: "Quitter", .german: "Beenden", .spanish: "Salir", .arabic: "إنهاء"
        ],
        .clearSearch: [
            .simplifiedChinese: "清除搜索", .traditionalChinese: "清除搜尋", .japanese: "検索をクリア", .korean: "검색 지우기",
            .english: "Clear search", .french: "Effacer la recherche", .german: "Suche löschen", .spanish: "Borrar búsqueda", .arabic: "مسح البحث"
        ],
        .spaceKey: [
            .simplifiedChinese: "空格", .traditionalChinese: "空白鍵", .japanese: "スペース", .korean: "스페이스",
            .english: "Space", .french: "Espace", .german: "Leertaste", .spanish: "Espacio", .arabic: "مسافة"
        ],
        .unknownKey: [
            .simplifiedChinese: "按键 %u", .traditionalChinese: "按鍵 %u", .japanese: "キー %u", .korean: "키 %u",
            .english: "Key %u", .french: "Touche %u", .german: "Taste %u", .spanish: "Tecla %u", .arabic: "مفتاح %u"
        ],
        .latestApps: [
            .simplifiedChinese: "最新", .traditionalChinese: "最新", .japanese: "新着", .korean: "최신",
            .english: "Latest", .french: "Nouveautés", .german: "Neu", .spanish: "Recientes", .arabic: "الأحدث"
        ],
        .newlyInstalled: [
            .simplifiedChinese: "新安装", .traditionalChinese: "新安裝", .japanese: "新規追加", .korean: "새로 설치됨",
            .english: "New apps", .french: "Nouveautés", .german: "Neu installiert", .spanish: "Nuevas", .arabic: "تطبيقات جديدة"
        ],
        .frequentApps: [
            .simplifiedChinese: "常用", .traditionalChinese: "常用", .japanese: "よく使う", .korean: "자주 사용",
            .english: "Frequent", .french: "Fréquentes", .german: "Häufig", .spanish: "Frecuentes", .arabic: "الأكثر استخدامًا"
        ],
        .pinApp: [
            .simplifiedChinese: "置顶", .traditionalChinese: "置頂", .japanese: "ピン留め", .korean: "고정",
            .english: "Pin", .french: "Épingler", .german: "Anheften", .spanish: "Fijar", .arabic: "تثبيت"
        ],
        .unpinApp: [
            .simplifiedChinese: "取消置顶", .traditionalChinese: "取消置頂", .japanese: "ピン留めを解除", .korean: "고정 해제",
            .english: "Unpin", .french: "Désépingler", .german: "Lösen", .spanish: "Desfijar", .arabic: "إلغاء التثبيت من الأعلى"
        ],
        .excludeFrequent: [
            .simplifiedChinese: "不在常用中显示", .traditionalChinese: "不在常用中顯示",
            .japanese: "「よく使う」に表示しない", .korean: "자주 사용에서 숨기기",
            .english: "Hide from Frequent", .french: "Masquer dans les apps fréquentes",
            .german: "Unter „Häufig“ ausblenden", .spanish: "Ocultar de Frecuentes", .arabic: "إخفاء من الأكثر استخدامًا"
        ],
        .allowFrequent: [
            .simplifiedChinese: "允许在常用中显示", .traditionalChinese: "允許在常用中顯示",
            .japanese: "「よく使う」への表示を許可", .korean: "자주 사용에 표시 허용",
            .english: "Allow in Frequent", .french: "Autoriser dans les apps fréquentes",
            .german: "Unter „Häufig“ zulassen", .spanish: "Permitir en Frecuentes", .arabic: "السماح بالظهور في الأكثر استخدامًا"
        ],
        .pinnedApps: [
            .simplifiedChinese: "置顶", .traditionalChinese: "置頂", .japanese: "ピン留め済み", .korean: "고정된 앱",
            .english: "Pinned", .french: "Épinglées", .german: "Angeheftet", .spanish: "Fijadas", .arabic: "المثبتة في الأعلى"
        ],
        .newBadge: [
            .simplifiedChinese: "新", .traditionalChinese: "新", .japanese: "新着", .korean: "신규",
            .english: "New", .french: "Nouv.", .german: "Neu", .spanish: "Nueva", .arabic: "جديد"
        ],
        .search: [
            .simplifiedChinese: "搜索", .traditionalChinese: "搜尋", .japanese: "検索", .korean: "검색",
            .english: "Search", .french: "Rechercher", .german: "Suchen", .spanish: "Buscar", .arabic: "بحث"
        ],
        .noSearchResults: [
            .simplifiedChinese: "未找到匹配的应用", .traditionalChinese: "找不到相符的 App", .japanese: "一致するアプリがありません", .korean: "일치하는 앱이 없습니다",
            .english: "No matching apps", .french: "Aucune app correspondante", .german: "Keine passenden Apps", .spanish: "No se encontraron apps", .arabic: "لا توجد تطبيقات مطابقة"
        ],
        .searchSuggestion: [
            .simplifiedChinese: "试试应用名称、拼音或首字母", .traditionalChinese: "試試 App 名稱、拼音或首字母", .japanese: "アプリ名の一部や頭文字で検索してみてください。", .korean: "앱 이름의 일부나 첫 글자로 검색해 보세요.",
            .english: "Try part of the app name or its initials.", .french: "Essayez une partie du nom de l’app ou ses initiales.", .german: "Versuche es mit einem Teil des App-Namens oder den Anfangsbuchstaben.", .spanish: "Prueba con parte del nombre de la app o sus iniciales.", .arabic: "جرّب كتابة جزء من اسم التطبيق أو الأحرف الأولى من كلماته."
        ],
        .searchHint: [
            .simplifiedChinese: "输入以筛选应用", .traditionalChinese: "輸入以篩選 App", .japanese: "入力してアプリを絞り込みます", .korean: "입력하여 앱 필터링",
            .english: "Type to filter apps", .french: "Saisissez du texte pour filtrer les apps", .german: "Tippe, um Apps zu filtern", .spanish: "Escribe para filtrar las apps", .arabic: "اكتب لتصفية التطبيقات"
        ],
        .open: [
            .simplifiedChinese: "打开", .traditionalChinese: "打開", .japanese: "開く", .korean: "열기",
            .english: "Open", .french: "Ouvrir", .german: "Öffnen", .spanish: "Abrir", .arabic: "فتح"
        ],
        .showInFinder: [
            .simplifiedChinese: "在 Finder 中显示", .traditionalChinese: "在 Finder 中顯示", .japanese: "Finder に表示", .korean: "Finder에서 보기",
            .english: "Show in Finder", .french: "Afficher dans le Finder", .german: "Im Finder anzeigen", .spanish: "Mostrar en el Finder", .arabic: "إظهار في Finder"
        ],
        .removeFromOrbitPad: [
            .simplifiedChinese: "从 LaunchSpace 移除", .traditionalChinese: "從 LaunchSpace 移除", .japanese: "LaunchSpace から削除", .korean: "LaunchSpace에서 제거",
            .english: "Remove from LaunchSpace", .french: "Retirer de LaunchSpace", .german: "Aus LaunchSpace entfernen", .spanish: "Quitar de LaunchSpace", .arabic: "إزالة من LaunchSpace"
        ],
        .rearrange: [
            .simplifiedChinese: "重新排列", .traditionalChinese: "重新排列", .japanese: "並べ替え", .korean: "재정렬",
            .english: "Rearrange", .french: "Réorganiser", .german: "Neu anordnen", .spanish: "Reorganizar", .arabic: "إعادة الترتيب"
        ],
        .folderPlaceholder: [
            .simplifiedChinese: "文件夹", .traditionalChinese: "資料夾", .japanese: "フォルダ", .korean: "폴더",
            .english: "Folder", .french: "Dossier", .german: "Ordner", .spanish: "Carpeta", .arabic: "مجلد"
        ],
        .renameFolder: [
            .simplifiedChinese: "重命名文件夹", .traditionalChinese: "重新命名資料夾", .japanese: "フォルダ名を変更", .korean: "폴더 이름 변경",
            .english: "Rename Folder", .french: "Renommer le dossier", .german: "Ordner umbenennen", .spanish: "Renombrar carpeta", .arabic: "إعادة تسمية المجلد"
        ],
        .closeFolder: [
            .simplifiedChinese: "关闭文件夹", .traditionalChinese: "關閉資料夾", .japanese: "フォルダを閉じる", .korean: "폴더 닫기",
            .english: "Close Folder", .french: "Fermer le dossier", .german: "Ordner schließen", .spanish: "Cerrar carpeta", .arabic: "إغلاق المجلد"
        ],
        .folderAccessibility: [
            .simplifiedChinese: "文件夹 %@，包含 %d 个应用", .traditionalChinese: "資料夾 %@，包含 %d 個 App", .japanese: "フォルダ %@、%d 個のアプリ", .korean: "폴더 %@, 앱 %d개",
            .english: "Folder %@, %d apps", .french: "Dossier %@, %d apps", .german: "Ordner %@, %d Apps", .spanish: "Carpeta %@, %d apps", .arabic: "المجلد %@، %d تطبيقات"
        ],
        .folderHint: [
            .simplifiedChinese: "点击打开文件夹", .traditionalChinese: "按一下以打開資料夾", .japanese: "クリックしてフォルダを開きます", .korean: "클릭하여 폴더 열기",
            .english: "Click to open folder", .french: "Cliquez pour ouvrir le dossier", .german: "Klicken, um den Ordner zu öffnen", .spanish: "Haz clic para abrir la carpeta", .arabic: "انقر لفتح المجلد"
        ],
        .appHint: [
            .simplifiedChinese: "点击启动 %@", .traditionalChinese: "按一下以啟動 %@", .japanese: "クリックして %@ を起動します", .korean: "클릭하여 %@ 실행",
            .english: "Click to launch %@", .french: "Cliquez pour lancer %@", .german: "Klicken, um %@ zu starten", .spanish: "Haz clic para abrir %@", .arabic: "انقر لتشغيل %@"
        ],
        .pageAccessibility: [
            .simplifiedChinese: "第 %d 页，共 %d 页", .traditionalChinese: "第 %d 頁，共 %d 頁", .japanese: "%d / %d ページ", .korean: "%d/%d페이지",
            .english: "Page %d of %d", .french: "Page %d sur %d", .german: "Seite %d von %d", .spanish: "Página %d de %d", .arabic: "الصفحة %d من %d"
        ],
        .gridItemAccessibility: [
            .simplifiedChinese: "第 %d 项，第 %d 页", .traditionalChinese: "第 %d 項，第 %d 頁", .japanese: "%2$d ページの項目 %1$d", .korean: "%2$d페이지의 항목 %1$d",
            .english: "Item %d on page %d", .french: "Élément %d sur la page %d", .german: "Element %d auf Seite %d", .spanish: "Elemento %d de la página %d", .arabic: "العنصر %d في الصفحة %d"
        ],
        .moveToTrashTitle: [
            .simplifiedChinese: "移到废纸篓？", .traditionalChinese: "移到垃圾桶？", .japanese: "ゴミ箱に入れますか？", .korean: "휴지통으로 이동할까요?",
            .english: "Move to Trash?", .french: "Placer dans la corbeille ?", .german: "In den Papierkorb bewegen?", .spanish: "¿Mover a la papelera?", .arabic: "نقل إلى سلة المهملات؟"
        ],
        .moveToTrash: [
            .simplifiedChinese: "移到废纸篓", .traditionalChinese: "移到垃圾桶", .japanese: "ゴミ箱に入れる", .korean: "휴지통으로 이동",
            .english: "Move to Trash", .french: "Placer dans la corbeille", .german: "In den Papierkorb bewegen", .spanish: "Mover a la papelera", .arabic: "نقل إلى سلة المهملات"
        ],
        .cancel: [
            .simplifiedChinese: "取消", .traditionalChinese: "取消", .japanese: "キャンセル", .korean: "취소",
            .english: "Cancel", .french: "Annuler", .german: "Abbrechen", .spanish: "Cancelar", .arabic: "إلغاء"
        ],
        .moveToTrashMessage: [
            .simplifiedChinese: "应用“%@”将移到废纸篓，并从 LaunchSpace 中移除。", .traditionalChinese: "App「%@」將移到垃圾桶，並從 LaunchSpace 中移除。", .japanese: "アプリ「%@」はゴミ箱に移動し、LaunchSpace から削除されます。", .korean: "‘%@’ 앱이 휴지통으로 이동하고 LaunchSpace에서 제거됩니다.",
            .english: "The app “%@” will be moved to the Trash and removed from LaunchSpace.", .french: "L’app « %@ » sera placée dans la corbeille et retirée de LaunchSpace.", .german: "Die App „%@“ wird in den Papierkorb verschoben und aus LaunchSpace entfernt.", .spanish: "La app «%@» se moverá a la papelera y se quitará de LaunchSpace.", .arabic: "سيُنقل تطبيق «%@» إلى سلة المهملات ويُزال من LaunchSpace."
        ],
        .trashInUse: [
            .simplifiedChinese: "“%@”正在使用中。请先退出应用，再试一次。", .traditionalChinese: "「%@」正在使用中。請先結束 App，再試一次。",
            .english: "“%@” is in use. Quit the app and try again.",
            .japanese: "「%@」は使用中です。アプリを終了してからやり直してください。", .korean: "‘%@’을(를) 사용 중입니다. 앱을 종료한 후 다시 시도하세요.",
            .french: "« %@ » est en cours d’utilisation. Quittez l’app et réessayez.", .german: "„%@“ wird verwendet. Beende die App und versuche es erneut.",
            .spanish: "«%@» está en uso. Cierra la app e inténtalo de nuevo.", .arabic: "«%@» قيد الاستخدام. أغلق التطبيق وحاول مجددًا."
        ],
        .trashReadOnly: [
            .simplifiedChinese: "“%@”位于只读磁盘上，无法移到废纸篓。", .traditionalChinese: "「%@」位於唯讀磁碟上，無法移到垃圾桶。",
            .english: "“%@” is on a read-only volume and can’t be moved to the Trash.",
            .japanese: "「%@」は読み出し専用のボリュームにあるため、ゴミ箱に移動できません。", .korean: "‘%@’은(는) 읽기 전용 볼륨에 있어 휴지통으로 옮길 수 없습니다.",
            .french: "« %@ » se trouve sur un volume en lecture seule et ne peut pas être placé dans la corbeille.", .german: "„%@“ liegt auf einem schreibgeschützten Volume und kann nicht in den Papierkorb bewegt werden.",
            .spanish: "«%@» está en un volumen de solo lectura y no se puede mover a la papelera.", .arabic: "«%@» موجود على قرص للقراءة فقط ولا يمكن نقله إلى سلة المهملات."
        ],
        .trashServiceUnavailable: [
            .simplifiedChinese: "无法连接到移除服务。请重新打开 LaunchSpace 后再试。", .traditionalChinese: "無法連接移除服務。請重新開啟 LaunchSpace 後再試。",
            .english: "Couldn’t reach the removal service. Reopen LaunchSpace and try again.",
            .japanese: "削除サービスに接続できません。LaunchSpace を開き直してやり直してください。", .korean: "제거 서비스에 연결할 수 없습니다. LaunchSpace를 다시 열고 시도하세요.",
            .french: "Service de suppression indisponible. Rouvrez LaunchSpace et réessayez.", .german: "Der Dienst zum Entfernen ist nicht erreichbar. Starte LaunchSpace erneut.",
            .spanish: "No se pudo conectar con el servicio de eliminación. Vuelve a abrir LaunchSpace e inténtalo de nuevo.", .arabic: "تعذر الاتصال بخدمة الإزالة. أعد فتح LaunchSpace وحاول مجددًا."
        ],
        .openAutomation: [
            .simplifiedChinese: "打开自动化设置", .traditionalChinese: "打開自動化設定", .english: "Open Automation Settings",
            .japanese: "オートメーション設定を開く", .korean: "자동화 설정 열기", .french: "Ouvrir Automatisation",
            .german: "Automation öffnen", .spanish: "Abrir Automatización", .arabic: "فتح إعدادات الأتمتة"
        ],
        .trashAutomationDenied: [
            .simplifiedChinese: "在“自动化”中展开 LaunchSpace，打开“访达”，再重试。若列表中没有 LaunchSpace，点击“在 Finder 中显示”，选中应用后按 ⌘⌫。",
            .traditionalChinese: "在「自動化」中展開 LaunchSpace，開啟 Finder 後再試。若沒有列出 LaunchSpace，請在 Finder 中顯示該 App，選取後按 ⌘⌫。",
            .english: "In Automation, expand LaunchSpace, turn on Finder and try again. If LaunchSpace isn’t listed, choose Show in Finder and press ⌘⌫ with the app selected.",
            .japanese: "「オートメーション」で LaunchSpace を展開し、Finder をオンにしてやり直してください。LaunchSpace がない場合は、Finder でアプリを選択して ⌘⌫ を押してください。",
            .korean: "자동화에서 LaunchSpace를 펼쳐 Finder를 켠 후 다시 시도하세요. LaunchSpace가 없으면 Finder에서 앱을 선택하고 ⌘⌫ 키를 누르세요.",
            .french: "Dans Automatisation, développez LaunchSpace, activez le Finder et réessayez. Si LaunchSpace est absent, sélectionnez l’app dans le Finder et appuyez sur ⌘⌫.",
            .german: "Klappe LaunchSpace unter Automation auf, aktiviere den Finder und versuche es erneut. Fehlt LaunchSpace, wähle die App im Finder aus und drücke ⌘⌫.",
            .spanish: "En Automatización, despliega LaunchSpace, activa Finder y vuelve a intentarlo. Si LaunchSpace no aparece, selecciona la app en Finder y pulsa ⌘⌫.",
            .arabic: "في الأتمتة، وسّع LaunchSpace وفعّل Finder ثم حاول مجددًا. إذا لم يظهر LaunchSpace، فحدد التطبيق في Finder واضغط على ⌘⌫."
        ],
        .appManagement: [
            .simplifiedChinese: "打开应用管理", .traditionalChinese: "打開 App 管理", .english: "Open App Management",
            .japanese: "アプリ管理を開く", .korean: "앱 관리 열기", .french: "Ouvrir Gestion des apps", .german: "App-Verwaltung öffnen",
            .spanish: "Abrir Gestión de apps", .arabic: "فتح إدارة التطبيقات"
        ],
        .trashFinderFallback: [
            .simplifiedChinese: "macOS 未允许移动“%@”。请检查“隐私与安全性”中的“应用管理”权限，或在访达中按 ⌘⌫ 移到废纸篓。",
            .traditionalChinese: "macOS 未允許移動「%@」。請檢查「隱私權與安全性」的「App 管理」權限，或在 Finder 中按 ⌘⌫ 移到垃圾桶。",
            .english: "macOS didn’t allow moving “%@”. Check App Management in Privacy & Security, or press ⌘⌫ in Finder.",
            .japanese: "「%@」の移動が許可されませんでした。「プライバシーとセキュリティ」の「アプリ管理」を確認するか、Finder で ⌘⌫ を押してください。",
            .korean: "‘%@’ 이동이 허용되지 않았습니다. 개인정보 보호 및 보안에서 앱 관리를 확인하거나 Finder에서 ⌘⌫ 키를 누르세요.",
            .french: "macOS a refusé le déplacement de « %@ ». Vérifiez Gestion des apps dans Confidentialité et sécurité ou appuyez sur ⌘⌫ dans le Finder.",
            .german: "macOS hat das Verschieben von „%@“ abgelehnt. Prüfe die App-Verwaltung unter Datenschutz & Sicherheit oder drücke ⌘⌫ im Finder.",
            .spanish: "macOS no ha permitido mover «%@». Comprueba Gestión de apps en Privacidad y seguridad o pulsa ⌘⌫ en Finder.",
            .arabic: "لم يسمح macOS بنقل «%@». تحقق من إدارة التطبيقات في الخصوصية والأمن أو اضغط على ⌘⌫ في Finder."
        ],
        .unableToMoveToTrash: [
            .simplifiedChinese: "无法移到废纸篓", .traditionalChinese: "無法移到垃圾桶", .japanese: "ゴミ箱に入れられません", .korean: "휴지통으로 이동할 수 없음",
            .english: "Unable to Move to Trash", .french: "Impossible de placer dans la corbeille", .german: "Konnte nicht in den Papierkorb bewegt werden", .spanish: "No se ha podido mover a la papelera", .arabic: "تعذر النقل إلى سلة المهملات"
        ],
        .ok: [
            .simplifiedChinese: "好", .traditionalChinese: "好", .japanese: "OK", .korean: "확인",
            .english: "OK", .french: "OK", .german: "OK", .spanish: "Aceptar", .arabic: "حسنًا"
        ]
    ]
}
