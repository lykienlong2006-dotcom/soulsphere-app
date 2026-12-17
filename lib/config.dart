// Giá trị được truyền lúc build bằng --dart-define (GitHub Actions lấy từ Secrets).
// Chạy thử trên máy: flutter run --dart-define=SUPABASE_URL=https://xxx.supabase.co --dart-define=SUPABASE_ANON_KEY=xxx
const String kSupabaseUrl = String.fromEnvironment('SUPABASE_URL', defaultValue: 'https://xxxxx.supabase.co');
const String kAnonKey = String.fromEnvironment('SUPABASE_ANON_KEY', defaultValue: 'ANON_PUBLIC_KEY');
const String kBucket = 'sphere-media';

// Giới hạn Supabase gói miễn phí: 50 MB / tệp.
const int kMaxUploadBytes = 50 * 1024 * 1024;
