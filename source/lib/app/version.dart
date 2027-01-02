/// رقم النسخة الظاهر في الواجهة — بيتغذى من البناء نفسه
/// (`--dart-define=APP_VERSION=x.y.z`) فمش مكتوب بإيد في أي شاشة.
const String kAppVersion = String.fromEnvironment('APP_VERSION', defaultValue: '2.3.0');
