(function () {
  'use strict';

  var REPO_OWNER = 'aleksandr88p';
  var REPO_NAME = 'MacDeskKit';
  var FALLBACK_RELEASE_URL = 'https://github.com/' + REPO_OWNER + '/' + REPO_NAME + '/releases/latest';
  var RELEASE_API_URL = 'https://api.github.com/repos/' + REPO_OWNER + '/' + REPO_NAME + '/releases/latest';

  var STORAGE_LANG_KEY = 'mdk-lang';
  var STORAGE_THEME_KEY = 'mdk-theme';

  var GALLERY_IMAGES = [
    { src: 'docs/screenshots/menu-overview.png', width: 329, height: 319 },
    { src: 'docs/screenshots/settings-window.png', width: 494, height: 475 },
    { src: 'docs/screenshots/menu-profiles.png', width: 441, height: 130 },
    { src: 'docs/screenshots/menu-caffeine.png', width: 498, height: 79 },
    { src: 'docs/screenshots/menu-lid-policy.png?v=2', width: 457, height: 127 },
    { src: 'docs/screenshots/menu-reports.png', width: 474, height: 80 },
    { src: 'docs/screenshots/menu-bar-icon.png', width: 248, height: 37 },
    { src: 'docs/screenshots/about-window.png', width: 319, height: 268 }
  ];

  var INSTALL_IMAGES = [
    { src: 'docs/screenshots/install-step-1-applications.jpg', width: 864, height: 504 },
    { src: 'docs/screenshots/install-step-2-not-opened.jpg', width: 514, height: 450 },
    { src: 'docs/screenshots/install-step-3-privacy-security.jpg', width: 692, height: 206 },
    { src: 'docs/screenshots/install-step-4-open-anyway.jpg', width: 256, height: 323 }
  ];

  var TRANSLATIONS = {
    en: {
      meta: {
        title: 'MacDeskKit — Your Mac. Your rules.',
        description: 'Lightweight, open-source macOS menu bar utility for MacBook: reliable lid-close sleep with external monitors, flexible Caffeine, Cursor Portal, local sleep reports, and experimental Dock Lock.'
      },
      a11y: {
        skip: 'Skip to main content',
        themeToggle: 'Toggle color theme',
        openMenu: 'Open menu',
        closeMenu: 'Close menu',
        prevScreenshot: 'Previous screenshot',
        nextScreenshot: 'Next screenshot',
        closePreview: 'Close preview'
      },
      nav: {
        features: 'Features',
        screenshots: 'Screenshots',
        install: 'Install',
        roadmap: 'Roadmap',
        docs: 'Docs',
        download: 'Download'
      },
      hero: {
        latestRelease: 'Latest stable release',
        latestReleaseFallback: 'Latest release on GitHub',
        releaseFallbackMeta: 'macOS DMG · GitHub Releases',
        headline: 'Your Mac. Your rules.',
        description: 'A lightweight macOS menu bar utility for MacBook. Reliable lid-close sleep with external monitors, flexible Caffeine, proportional Cursor Portal, local sleep reports, and experimental Dock Lock — all in one quiet, native app.',
        download: 'Download for macOS',
        github: 'View on GitHub',
        notarizationNotice: '<strong>First launch note:</strong> MacDeskKit is not notarized by Apple, so macOS may show a security warning on first launch.',
        installGuideLink: 'Step-by-step installation guide',
        badgeOpenSource: 'Free & Open Source',
        badgeLicense: 'MIT License'
      },
      showcase: {
        menuCaption: 'Menu bar control center',
        settingsCaption: 'Clean native Settings'
      },
      tags: {
        experimental: 'Experimental'
      },
      features: {
        eyebrow: 'Core Capabilities',
        title: 'Built for everyday MacBook workflows',
        lead: 'The MacDeskKit macOS app is event-driven, single-process, and completely local — no background polling, no network requests from the app, and no input logging.',
        cursorPortal: {
          title: 'Cursor Portal',
          desc: 'Move the cursor proportionally across the entire opposing edge of neighboring monitors (0% → 0% to 100% → 100%), even when screens differ in size or alignment — including while dragging windows. Enabled by default and toggleable anytime.',
          videoCaption: 'Animated demonstration of Cursor Portal'
        },
        dockLock: {
          title: 'Dock Lock',
          desc: 'Opt-in bottom-edge filter that helps keep the Dock on your MacBook display without turning off separate Spaces. Hold Option to bypass. Unintended jumps are rare in testing, though occasional cases may still occur.'
        },
        caffeine: {
          title: 'Caffeine',
          desc: 'Keep either the system only or both display and system awake using quick presets, a custom timer (up to 7 days), or indefinitely. Includes one-click toggle, optional auto-off on battery, and a subtle menu bar dot.'
        },
        lidControl: {
          title: 'Lid-Close Sleep Control',
          desc: 'Put your MacBook to sleep reliably when closing the lid — even on AC power with an external display attached — or switch to Desktop mode when you want to keep working with the lid closed.'
        },
        retryOnWake: {
          title: 'Retry on Wake',
          desc: 'If peripherals or system events trigger an unwanted full wake while the lid is closed, MacDeskKit can return the Mac to sleep on a configurable schedule (default 10 min, max 5 attempts) without interfering with DarkWake or Desktop mode.'
        },
        profiles: {
          title: 'Desktop Management Profiles',
          desc: 'Switch between five built-in profiles — Normal, Work, Desktop, Background, and Night — to apply the right combination of lid-close policy and Caffeine behavior in a single click.'
        },
        reports: {
          title: 'Local Sleep Reports',
          desc: 'Generate on-demand 10- and 24-hour plain-text reports summarizing sleep time, DarkWake, unwanted full wakes, closed-lid sessions, wake reasons, and active power assertions — stored and processed locally.'
        },
        launchAtLogin: {
          title: 'Launch at Login',
          desc: 'Starts automatically with macOS via native Login Items (SMAppService). Includes full English and Russian interface support and stays completely idle in the background until needed.'
        }
      },
      screenshots: {
        eyebrow: 'Interface',
        title: 'Native macOS look and feel',
        lead: 'Every screenshot below is captured directly from MacDeskKit. Click any image to inspect it up close.'
      },
      gallery: {
        items: [
          { title: 'Main menu', desc: 'Quick access to profiles, Caffeine, lid policy, Dock Lock, Cursor Portal, and reports.' },
          { title: 'Settings window', desc: 'Language, lid sleep delay, Retry on Wake schedule, Launch at login, and display modules.' },
          { title: 'Profiles', desc: 'Five built-in profiles covering Normal, Work, Desktop, Background, and Night setups.' },
          { title: 'Caffeine modes', desc: 'Keep the system or display awake with presets, custom timers, or indefinitely.' },
          { title: 'Lid-close policy', desc: 'Switch between forced sleep, Desktop mode, or macOS default lid behavior.' },
          { title: 'Local sleep reports', desc: 'Copy or inspect 10- and 24-hour sleep summaries, session breakdowns, and power assertions.' },
          { title: 'Menu bar icon', desc: 'Monochrome icon with a subtle indicator dot whenever Caffeine is active.' },
          { title: 'About MacDeskKit', desc: 'Version info, MIT license, and direct repository link.' }
        ]
      },
      install: {
        eyebrow: 'Getting Started',
        title: 'Installation & first launch',
        lead: 'Download the DMG from GitHub Releases and follow the four steps below to open MacDeskKit for the first time.',
        downloadBtn: 'Download DMG',
        releasesPageBtn: 'Official GitHub Releases',
        developerNote: {
          title: 'A note from the developer',
          p1: 'MacDeskKit is an independent, free and open-source project that I originally built to solve problems in my own daily Mac workflow.',
          p2: 'Currently, the app is not notarized by Apple, as I am not enrolled in Apple\'s paid Developer Program. Because of this, macOS may display a security warning on first launch.',
          p3: 'If the project gains a wider audience, I may consider Apple notarization in the future.',
          p4: 'Please download MacDeskKit only from the official GitHub Releases page.'
        },
        steps: [
          {
            title: 'Move to Applications and launch',
            desc: 'Open the downloaded DMG, drag <strong>MacDeskKit</strong> into the <strong>Applications</strong> folder, and try to open it.'
          },
          {
            title: 'Click “Done” on the macOS warning',
            desc: 'macOS will display <strong>“MacDeskKit” Not Opened</strong> because the app is not notarized by Apple. Click <strong>Done</strong> (do not move it to Bin).'
          },
          {
            title: 'Allow in Privacy & Security',
            desc: 'Open <strong>System Settings → Privacy &amp; Security</strong>, scroll down to <strong>Security</strong>, and click <strong>Open Anyway</strong> next to MacDeskKit if you trust the source.'
          },
          {
            title: 'Confirm first launch',
            desc: 'In the <strong>Open “MacDeskKit”?</strong> dialog, click <strong>Open Anyway</strong> (authenticate if prompted). You only need to do this once — the icon will appear in the menu bar.'
          }
        ],
        accessibility: {
          badge: 'Separate permission',
          title: 'Accessibility permission (for Cursor Portal & Dock Lock)',
          lead: 'Granting Accessibility access is separate from the first-launch approval above. It is required only for <strong>Cursor Portal</strong> and <strong>Dock Lock</strong>; all other features (profiles, lid-close sleep, Caffeine, local sleep reports) work without it.',
          pathLabel: 'Path in System Settings:',
          pathValue: 'System Settings → Privacy & Security → Accessibility',
          steps: [
            'Open <strong>System Settings → Privacy &amp; Security → Accessibility</strong>.',
            'Find <strong>MacDeskKit</strong> in the list and switch the toggle <strong>on</strong> (or click <strong>+</strong> and select <code>MacDeskKit.app</code> from <code>Applications</code>).',
            'Confirm with your macOS password or Touch ID if prompted. Because the app is ad-hoc signed, macOS may ask you to re-enable this toggle after updating.'
          ]
        },
        requirements: {
          title: 'System requirements',
          items: [
            '<strong>macOS 14.0 (Sonoma) or later</strong> — tested on MacBook Air M4 (Apple Silicon).',
            '<strong>Apple Silicon (arm64)</strong> — Intel Macs are not supported by the prebuilt DMG.',
            '<strong>MacBook hardware</strong> — designed for laptops with a built-in display and lid sensor; external display features require a connected monitor.',
            '<strong>Optional source build</strong> — Swift 6.0+ and Apple Command Line Tools (<code>sh Scripts/build-app.sh</code>).'
          ]
        },
        limitations: {
          title: 'Known limitations',
          items: [
            '<strong>No Apple Developer ID / notarization</strong> — ad-hoc signed; first launch requires “Open Anyway”, and Accessibility may need to be re-enabled after updates.',
            '<strong>Three or more displays</strong> — Cursor Portal and Dock Lock have been physically verified on a MacBook with one external monitor; setups with 3+ displays are not yet physically tested.',
            '<strong>Experimental Dock Lock</strong> — targets the built-in display with bottom Dock and separate Spaces; occasional unintended jumps may still happen.',
            '<strong>Bluetooth &amp; system wakes</strong> — macOS always controls final sleep; turning off wake-triggering Bluetooth peripherals or enabling Retry on Wake is recommended.'
          ]
        }
      },
      roadmap: {
        eyebrow: 'Future Directions',
        title: 'Roadmap',
        lead: 'Planned directions after v1.0.0. Items are not tied to specific future versions or release dates and may evolve based on feedback and macOS constraints.',
        items: [
          { title: 'Bluetooth disconnect & restore research', desc: 'Investigate reliable, macOS-compliant ways to prevent Bluetooth peripherals from waking a closed MacBook and restore connections cleanly.' },
          { title: 'Thermal & temperature research', desc: 'Explore lightweight, public-API-friendly monitoring of thermal state and temperature alongside sleep and workload diagnostics.' },
          { title: 'Expanded multi-monitor support', desc: 'Physical verification and refinement of Cursor Portal and Dock Lock on setups with three or more displays and complex layouts.' },
          { title: 'Dock Lock improvements', desc: 'Continue refining edge behavior, target display selection, and reliability with minimal energy overhead and no private APIs.' },
          { title: 'Custom profiles', desc: 'Create and edit custom profiles combining Caffeine modes, lid-close policies, and module toggles.' },
          { title: 'Automatic profile switching', desc: 'Event-driven profile switching based on power source, connected monitors, or context rules without background polling.' },
          { title: 'Global keyboard shortcuts', desc: 'Optional user-defined hotkeys for toggling Caffeine, switching profiles, or triggering Sleep Now.' },
          { title: 'Apple Shortcuts integration', desc: 'Expose core MacDeskKit actions to Apple Shortcuts for personal macOS automations.' },
          { title: 'Extended sleep statistics', desc: 'Longer local history windows, clearer trend summaries, and refined wake-reason breakdowns — kept 100% local.' }
        ]
      },
      docs: {
        eyebrow: 'Resources',
        title: 'Documentation & feedback',
        lead: 'Explore the full manuals, inspect the open-source codebase, or share a bug report or feature idea on GitHub.',
        groups: {
          releases: 'Releases & Source',
          guides: 'Guides & Roadmap',
          feedback: 'Feedback'
        },
        links: {
          latestRelease: 'Latest GitHub Release',
          allReleases: 'All Releases',
          sourceCode: 'Source Code on GitHub',
          guideEn: 'User Guide (English)',
          guideRu: 'Руководство пользователя (Русский)',
          roadmap: 'Roadmap',
          bugReport: 'Bug Report',
          featureRequest: 'Feature Request'
        },
        roadmapUrl: 'https://github.com/aleksandr88p/MacDeskKit/blob/main/ROADMAP.md'
      },
      footer: {
        author: 'Author: Aleksandr Pylaev',
        license: 'MIT License'
      }
    },
    ru: {
      meta: {
        title: 'MacDeskKit — Ваш Mac. Ваши правила.',
        description: 'Лёгкая утилита строки меню macOS для MacBook с открытым исходным кодом: надёжный сон при закрытии крышки с внешним монитором, гибкий Caffeine, Cursor Portal, локальные отчёты сна и экспериментальный Dock Lock.'
      },
      a11y: {
        skip: 'Перейти к основному содержанию',
        themeToggle: 'Переключить тему оформления',
        openMenu: 'Открыть меню',
        closeMenu: 'Закрыть меню',
        prevScreenshot: 'Предыдущий скриншот',
        nextScreenshot: 'Следующий скриншот',
        closePreview: 'Закрыть просмотр'
      },
      nav: {
        features: 'Функции',
        screenshots: 'Скриншоты',
        install: 'Установка',
        roadmap: 'Roadmap',
        docs: 'Документация',
        download: 'Скачать'
      },
      hero: {
        latestRelease: 'Последний стабильный релиз',
        latestReleaseFallback: 'Актуальный релиз на GitHub',
        releaseFallbackMeta: 'Образ DMG для macOS · GitHub Releases',
        headline: 'Ваш Mac. Ваши правила.',
        description: 'Лёгкая утилита строки меню macOS для MacBook. Надёжный сон при закрытии крышки с внешним монитором, гибкий Caffeine, плавный Cursor Portal, локальные отчёты сна и экспериментальный Dock Lock — в одном тихом нативном приложении.',
        download: 'Скачать для macOS',
        github: 'Открыть на GitHub',
        notarizationNotice: '<strong>Перед первым запуском:</strong> приложение не имеет нотариализации Apple, поэтому при первом запуске macOS может показать предупреждение безопасности.',
        installGuideLink: 'Пошаговая инструкция установки',
        badgeOpenSource: 'Бесплатно и Open Source',
        badgeLicense: 'Лицензия MIT'
      },
      showcase: {
        menuCaption: 'Главное меню в строке меню',
        settingsCaption: 'Аккуратные нативные настройки'
      },
      tags: {
        experimental: 'Экспериментально'
      },
      features: {
        eyebrow: 'Основные возможности',
        title: 'Создано для повседневной работы за MacBook',
        lead: 'Приложение MacDeskKit для macOS работает событийно в одном процессе и полностью локально — без фонового опроса, сетевых запросов со стороны приложения и логирования ввода.',
        cursorPortal: {
          title: 'Cursor Portal',
          desc: 'Пропорционально переводит курсор по всей границе между соседними мониторами (0% → 0% … 100% → 100%), даже если экраны различаются по размеру или смещены — включая перетаскивание окон. Включён по умолчанию и отключается в один клик.',
          videoCaption: 'Анимированная демонстрация работы Cursor Portal'
        },
        dockLock: {
          title: 'Dock Lock',
          desc: 'Опциональный фильтр нижней кромки внешнего монитора, помогающий удерживать Dock на экране MacBook без отключения отдельных Spaces (удерживайте Option для обхода). В тестировании перескоки стали редкими, но отдельные случаи всё ещё возможны.'
        },
        caffeine: {
          title: 'Caffeine',
          desc: 'Удерживает от сна только систему или экран и систему по пресетам, своему таймеру (до 7 суток) или бессрочно. Быстрое переключение в один клик, опция отключения на батарее и аккуратная точка на иконке в строке меню.'
        },
        lidControl: {
          title: 'Контроль сна при закрытии крышки',
          desc: 'Надёжно отправляет MacBook в сон при закрытии крышки — даже при подключённых зарядке и внешнем мониторе — либо позволяет работать с закрытой крышкой в режиме Desktop.'
        },
        retryOnWake: {
          title: 'Повторный сон после пробуждения',
          desc: 'Если периферия или системные события вызвали нежелательное полное пробуждение с закрытой крышкой, MacDeskKit вернёт Mac в сон по настраиваемому расписанию (по умолчанию 10 мин, до 5 попыток), не затрагивая DarkWake и режим Desktop.'
        },
        profiles: {
          title: 'Профили рабочего стола',
          desc: 'Пять встроенных профилей — Normal, Work, Desktop, Background и Night — позволяют в один клик применить нужную комбинацию политики крышки и режима Caffeine.'
        },
        reports: {
          title: 'Локальные отчёты сна',
          desc: 'Текстовые отчёты за 10 и 24 часа по требованию: сводка времени сна, DarkWake, нежелательных полных пробуждений, разбивка по сессиям закрытой крышки, причины пробуждений и активные блокировки питания — полностью локально.'
        },
        launchAtLogin: {
          title: 'Запуск при входе',
          desc: 'Автоматический запуск вместе с macOS через штатные «Объекты входа» (SMAppService). Полная поддержка русского и английского языков и нулевая фоновая активность в простое.'
        }
      },
      screenshots: {
        eyebrow: 'Интерфейс',
        title: 'Нативный вид и логика macOS',
        lead: 'Все скриншоты сделаны непосредственно в приложении MacDeskKit. Нажмите на любое изображение, чтобы рассмотреть детали.'
      },
      gallery: {
        items: [
          { title: 'Главное меню', desc: 'Быстрый доступ к профилям, Caffeine, политике крышки, Dock Lock, Cursor Portal и отчётам.' },
          { title: 'Окно настроек', desc: 'Язык, задержка сна при закрытии крышки, расписание повторного сна, запуск при входе и модули дисплеев.' },
          { title: 'Профили', desc: 'Пять встроенных профилей для сценариев Normal, Work, Desktop, Background и Night.' },
          { title: 'Режимы Caffeine', desc: 'Удержание системы или экрана по пресетам, произвольному таймеру или бессрочно.' },
          { title: 'Политика крышки', desc: 'Переключение между принудительным сном, режимом Desktop и стандартным поведением macOS.' },
          { title: 'Локальные отчёты сна', desc: 'Копирование и просмотр сводок за 10 и 24 часа, сессий закрытой крышки и блокировок питания.' },
          { title: 'Иконка в строке меню', desc: 'Монохромная иконка с аккуратной точкой-индикатором при активном Caffeine.' },
          { title: 'О MacDeskKit', desc: 'Информация о версии, лицензия MIT и прямая ссылка на репозиторий.' }
        ]
      },
      install: {
        eyebrow: 'Начало работы',
        title: 'Установка и первый запуск',
        lead: 'Скачайте DMG со страницы GitHub Releases и выполните четыре простых шага ниже для первого запуска MacDeskKit.',
        downloadBtn: 'Скачать DMG',
        releasesPageBtn: 'Официальный GitHub Releases',
        developerNote: {
          title: 'От автора',
          p1: 'MacDeskKit — независимый, бесплатный проект с открытым исходным кодом, который я изначально создал для решения проблем, возникающих у меня при повседневной работе на Mac.',
          p2: 'Сейчас приложение не имеет нотариализации Apple, поскольку я не участвую в платной программе Apple Developer. Поэтому при первом запуске macOS может показать предупреждение безопасности.',
          p3: 'Если аудитория проекта вырастет, я рассмотрю возможность нотариализации в будущем.',
          p4: 'Скачивайте MacDeskKit только с официальной страницы GitHub Releases.'
        },
        steps: [
          {
            title: 'Перетащите в Applications и запустите',
            desc: 'Откройте скачанный DMG, перетащите <strong>MacDeskKit</strong> в папку <strong>Applications</strong> («Программы») и попробуйте запустить приложение.'
          },
          {
            title: 'Нажмите «Готово» (Done) в предупреждении macOS',
            desc: 'macOS покажет окно <strong>«MacDeskKit» Not Opened</strong>, так как приложение не имеет нотариализации Apple. Нажмите <strong>Done</strong> («Готово»), не перемещая приложение в корзину.'
          },
          {
            title: 'Разрешите запуск в Privacy & Security',
            desc: 'Откройте <strong>Системные настройки → Конфиденциальность и безопасность</strong> (Privacy &amp; Security), прокрутите до раздела безопасности и нажмите <strong>Open Anyway</strong> («Открыть всё равно») рядом с MacDeskKit, если доверяете источнику.'
          },
          {
            title: 'Подтвердите первый запуск',
            desc: 'В окне подтверждения <strong>Open “MacDeskKit”?</strong> нажмите <strong>Open Anyway</strong> («Открыть всё равно») и при запросе введите пароль или используйте Touch ID. Это нужно сделать только один раз — иконка появится в строке меню.'
          }
        ],
        accessibility: {
          badge: 'Отдельное разрешение',
          title: 'Разрешение «Универсальный доступ» (для Cursor Portal и Dock Lock)',
          lead: 'Предоставление доступа в «Универсальном доступе» (Accessibility) — это отдельное разрешение macOS, не связанное с подтверждением первого запуска выше. Оно требуется только для <strong>Cursor Portal</strong> и <strong>Dock Lock</strong>; все остальные функции (профили, сон при закрытии крышки, Caffeine, локальные отчёты сна) работают без него.',
          pathLabel: 'Путь в системных настройках:',
          pathValue: 'Системные настройки → Конфиденциальность и безопасность → Универсальный доступ',
          steps: [
            'Откройте <strong>Системные настройки → Конфиденциальность и безопасность → Универсальный доступ</strong> (System Settings → Privacy &amp; Security → Accessibility).',
            'Найдите <strong>MacDeskKit</strong> в списке и включите переключатель (или нажмите <strong>+</strong> и выберите <code>MacDeskKit.app</code> из папки <code>Applications</code>).',
            'Подтвердите действие паролем или Touch ID. Поскольку приложение подписано ad-hoc, после обновления macOS может потребовать включить этот переключатель заново.'
          ]
        },
        requirements: {
          title: 'Системные требования',
          items: [
            '<strong>macOS 14.0 (Sonoma) или новее</strong> — проверено на MacBook Air M4 (Apple Silicon).',
            '<strong>Apple Silicon (arm64)</strong> — Intel Mac не поддерживаются готовой сборкой DMG.',
            '<strong>Ноутбуки MacBook</strong> — встроенный экран и датчик крышки; функции внешнего дисплея требуют подключённого монитора.',
            '<strong>Сборка из исходников (опционально)</strong> — Swift 6.0+ и Apple Command Line Tools (<code>sh Scripts/build-app.sh</code>).'
          ]
        },
        limitations: {
          title: 'Известные ограничения',
          items: [
            '<strong>Без Apple Developer ID и нотариализации</strong> — ad-hoc подпись; первый запуск требует «Открыть всё равно», а после обновления может потребоваться заново включить Accessibility.',
            '<strong>Три и более дисплеев</strong> — Cursor Portal и Dock Lock физически проверены на MacBook с одним внешним монитором; конфигурации с 3+ дисплеями пока физически не проверены.',
            '<strong>Экспериментальный Dock Lock</strong> — рассчитан на встроенный экран, нижний Dock и отдельные Spaces; редкие непреднамеренные перескоки всё ещё возможны.',
            '<strong>Bluetooth и системные пробуждения</strong> — окончательное решение о сне всегда принимает macOS; рекомендуется отключать проблемную Bluetooth-периферию или использовать повторный сон.'
          ]
        }
      },
      roadmap: {
        eyebrow: 'Дальнейшее развитие',
        title: 'Дорожная карта',
        lead: 'Запланированные направления развития после v1.0.0. Пункты не привязаны к конкретным версиям или срокам и могут меняться с учётом отзывов и ограничений macOS.',
        items: [
          { title: 'Исследование отключения и восстановления Bluetooth', desc: 'Поиск надёжных и корректных в рамках macOS способов предотвращать пробуждения закрытого MacBook от Bluetooth-периферии с последующим восстановлением связи.' },
          { title: 'Исследование температуры и теплового состояния', desc: 'Изучение лёгкого мониторинга теплового состояния и температуры через публичные API macOS рядом со сводками сна.' },
          { title: 'Расширение поддержки нескольких мониторов', desc: 'Физическая проверка и доработка Cursor Portal и Dock Lock для конфигураций с тремя и более дисплеями и сложным расположением экранов.' },
          { title: 'Улучшение Dock Lock', desc: 'Дальнейшее повышение надёжности, выбор целевого дисплея и аккуратная работа на краях экрана при минимальном расходе энергии и без приватных API.' },
          { title: 'Пользовательские профили', desc: 'Создание и настройка собственных профилей с нужными параметрами Caffeine, политики крышки и модулей.' },
          { title: 'Автоматическое переключение профилей', desc: 'Событийное переключение профилей по источнику питания, подключённым мониторам или другим условиям без фонового опроса.' },
          { title: 'Глобальные горячие клавиши', desc: 'Опциональные сочетания клавиш для переключения Caffeine, профилей и команды «Усыпить сейчас».' },
          { title: 'Интеграция с Apple Shortcuts', desc: 'Поддержка основных действий MacDeskKit в «Командах» macOS для пользовательских автоматизаций.' },
          { title: 'Расширенная статистика сна', desc: 'Более длинные локальные периоды наблюдений, наглядные сводки и уточнённый разбор причин пробуждений — полностью локально.' }
        ]
      },
      docs: {
        eyebrow: 'Материалы',
        title: 'Документация и обратная связь',
        lead: 'Изучите подробные руководства, откройте исходный код или поделитесь отчётом об ошибке и идеями на GitHub.',
        groups: {
          releases: 'Релизы и исходный код',
          guides: 'Руководства и Roadmap',
          feedback: 'Обратная связь'
        },
        links: {
          latestRelease: 'Последний релиз на GitHub',
          allReleases: 'Все выпущенные версии',
          sourceCode: 'Исходный код на GitHub',
          guideEn: 'User Guide (English)',
          guideRu: 'Руководство пользователя (Русский)',
          roadmap: 'Дорожная карта (Roadmap)',
          bugReport: 'Сообщить об ошибке (Bug Report)',
          featureRequest: 'Предложить функцию (Feature Request)'
        },
        roadmapUrl: 'https://github.com/aleksandr88p/MacDeskKit/blob/main/ROADMAP.ru.md'
      },
      footer: {
        author: 'Автор: Aleksandr Pylaev',
        license: 'Лицензия MIT'
      }
    }
  };

  var state = {
    lang: 'en',
    theme: 'light',
    lightboxGroup: 'gallery',
    lightboxIndex: -1,
    lastFocused: null,
    release: null
  };

  function getNested(obj, path) {
    return path.split('.').reduce(function (acc, key) {
      return acc && acc[key] !== undefined ? acc[key] : undefined;
    }, obj);
  }

  function formatBytes(bytes) {
    if (typeof bytes !== 'number' || !isFinite(bytes) || bytes <= 0) {
      return '';
    }
    var units = ['B', 'KB', 'MB', 'GB'];
    var value = bytes;
    var unitIdx = 0;
    while (value >= 1024 && unitIdx < units.length - 1) {
      value /= 1024;
      unitIdx += 1;
    }
    return (unitIdx === 0 ? value.toFixed(0) : value.toFixed(1)) + ' ' + units[unitIdx];
  }

  /* Theme Handling */
  function applyTheme(theme, persist) {
    state.theme = theme === 'dark' ? 'dark' : 'light';
    document.documentElement.setAttribute('data-theme', state.theme);
    if (persist) {
      try {
        localStorage.setItem(STORAGE_THEME_KEY, state.theme);
      } catch (e) {
        // Ignore storage errors in restricted environments
      }
    }
  }

  function initTheme() {
    var saved = null;
    try {
      saved = localStorage.getItem(STORAGE_THEME_KEY);
    } catch (e) {
      saved = null;
    }
    var media = window.matchMedia ? window.matchMedia('(prefers-color-scheme: dark)') : null;
    var initial = (saved === 'light' || saved === 'dark') ? saved : (media && media.matches ? 'dark' : 'light');
    applyTheme(initial, false);

    if (media) {
      var onChange = function (event) {
        var currentSaved = null;
        try {
          currentSaved = localStorage.getItem(STORAGE_THEME_KEY);
        } catch (e) {
          currentSaved = null;
        }
        if (currentSaved !== 'light' && currentSaved !== 'dark') {
          applyTheme(event.matches ? 'dark' : 'light', false);
        }
      };
      if (typeof media.addEventListener === 'function') {
        media.addEventListener('change', onChange);
      } else if (typeof media.addListener === 'function') {
        media.addListener(onChange);
      }
    }

    var toggleBtn = document.getElementById('theme-toggle');
    if (toggleBtn) {
      toggleBtn.addEventListener('click', function () {
        applyTheme(state.theme === 'dark' ? 'light' : 'dark', true);
      });
    }
  }

  /* Language Handling */
  function applyLanguage(lang, persist) {
    state.lang = lang === 'ru' ? 'ru' : 'en';
    var dict = TRANSLATIONS[state.lang];

    document.documentElement.lang = state.lang;
    document.title = dict.meta.title;

    var metaDesc = document.querySelector('meta[name="description"]');
    if (metaDesc) {
      metaDesc.setAttribute('content', dict.meta.description);
    }

    var elements = document.querySelectorAll('[data-i18n]');
    elements.forEach(function (el) {
      var key = el.getAttribute('data-i18n');
      var value = getNested(dict, key);
      if (typeof value === 'string') {
        if (value.indexOf('<') !== -1) {
          el.innerHTML = value;
        } else {
          el.textContent = value;
        }
      }
    });

    var roadmapDocLink = document.getElementById('roadmap-doc-link');
    if (roadmapDocLink) {
      roadmapDocLink.setAttribute('href', dict.docs.roadmapUrl);
    }

    var themeToggle = document.getElementById('theme-toggle');
    if (themeToggle) {
      themeToggle.setAttribute('aria-label', dict.a11y.themeToggle);
      themeToggle.setAttribute('title', dict.a11y.themeToggle);
    }

    var prevBtn = document.getElementById('lightbox-prev');
    var nextBtn = document.getElementById('lightbox-next');
    var closeBtn = document.querySelector('.lightbox-close');
    if (prevBtn) prevBtn.setAttribute('aria-label', dict.a11y.prevScreenshot);
    if (nextBtn) nextBtn.setAttribute('aria-label', dict.a11y.nextScreenshot);
    if (closeBtn) closeBtn.setAttribute('aria-label', dict.a11y.closePreview);

    document.querySelectorAll('.lang-btn').forEach(function (btn) {
      var isCurrent = btn.getAttribute('data-lang') === state.lang;
      btn.classList.toggle('is-active', isCurrent);
      btn.setAttribute('aria-pressed', isCurrent ? 'true' : 'false');
    });

    if (state.lightboxIndex >= 0) {
      renderLightbox(state.lightboxIndex);
    }

    renderReleaseState();

    if (persist) {
      try {
        localStorage.setItem(STORAGE_LANG_KEY, state.lang);
      } catch (e) {
        // Ignore storage errors
      }
    }
  }

  function initLanguage() {
    var saved = null;
    try {
      saved = localStorage.getItem(STORAGE_LANG_KEY);
    } catch (e) {
      saved = null;
    }
    applyLanguage(saved === 'ru' ? 'ru' : 'en', false);

    document.querySelectorAll('.lang-btn').forEach(function (btn) {
      btn.addEventListener('click', function () {
        applyLanguage(btn.getAttribute('data-lang'), true);
      });
    });
  }

  /* Mobile Menu */
  function initMobileMenu() {
    var toggle = document.getElementById('mobile-menu-toggle');
    var menu = document.getElementById('mobile-nav');
    if (!toggle || !menu) return;

    function setOpen(open) {
      menu.hidden = !open;
      toggle.setAttribute('aria-expanded', open ? 'true' : 'false');
      var dict = TRANSLATIONS[state.lang];
      toggle.setAttribute('aria-label', open ? dict.a11y.closeMenu : dict.a11y.openMenu);
    }

    toggle.addEventListener('click', function () {
      setOpen(menu.hidden);
    });

    menu.querySelectorAll('a').forEach(function (link) {
      link.addEventListener('click', function () {
        setOpen(false);
      });
    });

    window.addEventListener('resize', function () {
      if (window.innerWidth > 820 && !menu.hidden) {
        setOpen(false);
      }
    });
  }

  /* Lightbox Gallery */
  function stripHtml(html) {
    var tmp = document.createElement('div');
    tmp.innerHTML = String(html || '');
    return tmp.textContent || tmp.innerText || '';
  }

  function renderLightbox(index, group) {
    var activeGroup = group || state.lightboxGroup || 'gallery';
    state.lightboxGroup = activeGroup;

    var images = activeGroup === 'install' ? INSTALL_IMAGES : GALLERY_IMAGES;
    var total = images.length;
    var safeIndex = ((index % total) + total) % total;
    state.lightboxIndex = safeIndex;

    var imgMeta = images[safeIndex];
    var copy = activeGroup === 'install'
      ? TRANSLATIONS[state.lang].install.steps[safeIndex]
      : TRANSLATIONS[state.lang].gallery.items[safeIndex];

    var imgEl = document.getElementById('lightbox-img');
    var titleEl = document.getElementById('lightbox-title');
    var descEl = document.getElementById('lightbox-desc');
    var counterEl = document.getElementById('lightbox-counter');

    if (imgEl) {
      imgEl.src = imgMeta.src;
      imgEl.alt = copy ? copy.title : '';
    }
    if (titleEl && copy) titleEl.textContent = copy.title;
    if (descEl && copy) descEl.textContent = stripHtml(copy.desc);
    if (counterEl) counterEl.textContent = (safeIndex + 1) + ' / ' + total;
  }

  function initLightbox() {
    var modal = document.getElementById('lightbox');
    if (!modal) return;

    function openLightbox(index, group) {
      state.lastFocused = document.activeElement;
      renderLightbox(index, group);
      modal.hidden = false;
      document.body.style.overflow = 'hidden';
      var closeBtn = modal.querySelector('.lightbox-close');
      if (closeBtn) closeBtn.focus();
    }

    function closeLightbox() {
      modal.hidden = true;
      document.body.style.overflow = '';
      state.lightboxIndex = -1;
      if (state.lastFocused && typeof state.lastFocused.focus === 'function') {
        state.lastFocused.focus();
      }
    }

    document.querySelectorAll('[data-gallery-index]').forEach(function (trigger) {
      trigger.addEventListener('click', function () {
        var idx = parseInt(trigger.getAttribute('data-gallery-index'), 10);
        if (!isNaN(idx)) {
          openLightbox(idx, 'gallery');
        }
      });
    });

    document.querySelectorAll('[data-lightbox-group]').forEach(function (trigger) {
      trigger.addEventListener('click', function () {
        var group = trigger.getAttribute('data-lightbox-group') || 'gallery';
        var idx = parseInt(trigger.getAttribute('data-lightbox-index'), 10);
        if (!isNaN(idx)) {
          openLightbox(idx, group);
        }
      });
    });

    modal.querySelectorAll('[data-lightbox-close]').forEach(function (el) {
      el.addEventListener('click', closeLightbox);
    });

    var prevBtn = document.getElementById('lightbox-prev');
    var nextBtn = document.getElementById('lightbox-next');
    if (prevBtn) {
      prevBtn.addEventListener('click', function () {
        renderLightbox(state.lightboxIndex - 1);
      });
    }
    if (nextBtn) {
      nextBtn.addEventListener('click', function () {
        renderLightbox(state.lightboxIndex + 1);
      });
    }

    document.addEventListener('keydown', function (event) {
      if (modal.hidden) return;
      if (event.key === 'Escape') {
        closeLightbox();
      } else if (event.key === 'ArrowLeft') {
        renderLightbox(state.lightboxIndex - 1);
      } else if (event.key === 'ArrowRight') {
        renderLightbox(state.lightboxIndex + 1);
      }
    });
  }

  /* Latest Release Auto-Update via GitHub API */
  function renderReleaseState() {
    var dict = TRANSLATIONS[state.lang];
    var info = state.release;
    var hasLiveRelease = Boolean(info && info.version);
    var downloadUrl = (info && info.downloadUrl) ? info.downloadUrl : FALLBACK_RELEASE_URL;

    document.querySelectorAll('.js-version-wrap').forEach(function (wrap) {
      wrap.hidden = !hasLiveRelease;
    });

    document.querySelectorAll('.js-version-label').forEach(function (el) {
      if (hasLiveRelease) {
        el.textContent = info.version;
        el.hidden = false;
      } else {
        el.textContent = '';
        el.hidden = true;
      }
    });

    document.querySelectorAll('.js-version-status').forEach(function (el) {
      el.textContent = hasLiveRelease ? dict.hero.latestRelease : dict.hero.latestReleaseFallback;
    });

    document.querySelectorAll('.js-download-link').forEach(function (link) {
      link.setAttribute('href', downloadUrl);
    });

    document.querySelectorAll('.js-release-asset').forEach(function (el) {
      el.textContent = (hasLiveRelease && info.assetName) ? info.assetName : dict.hero.releaseFallbackMeta;
    });

    document.querySelectorAll('.js-release-size-wrap').forEach(function (wrap) {
      var sizeEl = wrap.querySelector('.js-release-size');
      if (hasLiveRelease && info.sizeText && sizeEl) {
        sizeEl.textContent = info.sizeText;
        wrap.hidden = false;
      } else {
        if (sizeEl) sizeEl.textContent = '';
        wrap.hidden = true;
      }
    });
  }

  function fetchLatestRelease() {
    if (typeof window.fetch !== 'function') {
      state.release = null;
      renderReleaseState();
      return;
    }

    var controller = typeof window.AbortController === 'function' ? new AbortController() : null;
    var timer = controller ? window.setTimeout(function () { controller.abort(); }, 6000) : null;

    fetch(RELEASE_API_URL, {
      headers: { Accept: 'application/vnd.github+json' },
      cache: 'no-cache',
      signal: controller ? controller.signal : undefined
    })
      .then(function (response) {
        if (!response.ok) {
          throw new Error('GitHub API status ' + response.status);
        }
        return response.json();
      })
      .then(function (release) {
        if (!release || release.draft || release.prerelease || !release.tag_name) {
          state.release = null;
          renderReleaseState();
          return;
        }
        var version = String(release.tag_name).trim();
        var assets = Array.isArray(release.assets) ? release.assets : [];
        var dmgAsset = assets.find(function (asset) {
          return asset && typeof asset.name === 'string' && asset.name.toLowerCase().endsWith('.dmg');
        });

        state.release = {
          version: version,
          downloadUrl: (dmgAsset && dmgAsset.browser_download_url) ? dmgAsset.browser_download_url : (release.html_url || FALLBACK_RELEASE_URL),
          assetName: (dmgAsset && dmgAsset.name) ? dmgAsset.name : ('MacDeskKit-' + version.replace(/^v/, '') + '.dmg'),
          sizeText: (dmgAsset && typeof dmgAsset.size === 'number') ? formatBytes(dmgAsset.size) : ''
        };
        renderReleaseState();
      })
      .catch(function () {
        state.release = null;
        renderReleaseState();
      })
      .finally(function () {
        if (timer) window.clearTimeout(timer);
      });
  }

  /* Cursor Portal Demo Video: viewport autoplay with manual pause & reduced-motion support */
  function initCursorPortalVideo() {
    var video = document.getElementById('cursor-portal-video');
    if (!video) return;

    video.muted = true;
    video.loop = true;

    var motionQuery = window.matchMedia ? window.matchMedia('(prefers-reduced-motion: reduce)') : null;
    if (typeof window.IntersectionObserver !== 'function') {
      return;
    }

    var userPaused = false;
    var programmaticPause = false;
    var programmaticPlay = false;
    var isVisible = false;

    function isReducedMotion() {
      return Boolean(motionQuery && motionQuery.matches);
    }

    function pauseProgrammatically() {
      if (video.paused) return;
      programmaticPause = true;
      video.pause();
    }

    function playProgrammatically() {
      if (userPaused || isReducedMotion() || !video.paused) return;
      programmaticPlay = true;
      var playPromise = video.play();
      if (playPromise && typeof playPromise.then === 'function') {
        playPromise.then(function () {
          programmaticPlay = false;
        }).catch(function () {
          programmaticPlay = false;
        });
      } else {
        programmaticPlay = false;
      }
    }

    video.addEventListener('pause', function () {
      if (programmaticPause) {
        programmaticPause = false;
        return;
      }
      if (!video.ended) {
        userPaused = true;
      }
    });

    video.addEventListener('play', function () {
      if (!programmaticPlay) {
        userPaused = false;
      }
    });

    if (motionQuery) {
      var onMotionChange = function () {
        if (isReducedMotion()) {
          pauseProgrammatically();
        } else if (isVisible && !userPaused) {
          playProgrammatically();
        }
      };
      if (typeof motionQuery.addEventListener === 'function') {
        motionQuery.addEventListener('change', onMotionChange);
      } else if (typeof motionQuery.addListener === 'function') {
        motionQuery.addListener(onMotionChange);
      }
    }

    var observer = new IntersectionObserver(function (entries) {
      entries.forEach(function (entry) {
        if (entry.target !== video) return;
        isVisible = entry.isIntersecting;
        if (entry.isIntersecting) {
          playProgrammatically();
        } else {
          pauseProgrammatically();
        }
      });
    }, { threshold: 0.25 });

    observer.observe(video);
  }

  /* Subtle Scroll Reveal */
  function initReveal() {
    if (window.matchMedia && window.matchMedia('(prefers-reduced-motion: reduce)').matches) {
      return;
    }
    if (typeof window.IntersectionObserver !== 'function') {
      return;
    }

    document.documentElement.classList.add('js-enabled');
    var nodes = document.querySelectorAll('.reveal');
    var observer = new IntersectionObserver(function (entries) {
      entries.forEach(function (entry) {
        if (entry.isIntersecting) {
          entry.target.classList.add('is-visible');
          observer.unobserve(entry.target);
        }
      });
    }, { threshold: 0.08, rootMargin: '0px 0px -24px 0px' });

    nodes.forEach(function (node) {
      observer.observe(node);
    });
  }

  document.addEventListener('DOMContentLoaded', function () {
    initTheme();
    initLanguage();
    initMobileMenu();
    initLightbox();
    initCursorPortalVideo();
    initReveal();
    fetchLatestRelease();
  });
})();
