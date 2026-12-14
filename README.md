# PhimHut Backend (API & HLS Video Pipeline)

Backend API cho hệ thống xem phim trực tuyến **PhimHut**, xây dựng bằng **Ruby on Rails 8**, **PostgreSQL**, **Redis + Sidekiq**, **FFmpeg** và lưu trữ/streaming video HLS qua **Cloudflare R2**.

---

## 1. Kiến trúc & Công nghệ

- **Framework:** Ruby on Rails 8 (API mode) — Ruby `3.4.10`
- **Database:** PostgreSQL (mặc định chạy ở port `5433`)
- **Background Job & Queue:** Sidekiq + Redis (chạy qua Docker)
- **Video Processing:** FFmpeg / FFprobe (đã cài sẵn trong Docker image `Dockerfile.dev` của Sidekiq)
- **Object Storage & Streaming:** Cloudflare R2 (S3-compatible) + Presigned URL cho HLS (`.m3u8` / `.ts`)
- **Metadata Phim:** TMDB API (`TmdbService`, `MovieImporterService`)
- **Frontend đi kèm:** `phimhut-frontend` (React + Vite + `hls.js`, chạy ở `http://localhost:5173`)

---

## 2. Yêu cầu cài đặt trên máy (Prerequisites)

Trước khi bắt đầu, hãy đảm bảo máy của bạn đã cài đặt:
1. **Git**
2. **Ruby `3.4.10`** & **Bundler** (khuyên dùng `rbenv` / `asdf` / `mise` hoặc RubyInstaller trên Windows)
3. **PostgreSQL** (bản 14+ khuyến nghị)
4. **Docker Desktop** (để chạy Redis và Sidekiq Worker có sẵn FFmpeg)
5. **Node.js (v18+ / v20+)** nếu chạy kèm `phimhut-frontend`

---

## 3. Hướng dẫn cài đặt từng bước

### Bước 1: Clone repository và cài đặt gem

```bash
git clone <URL_REPO_PHIMHUT_BACKEND>
cd phimhut-backend
bundle install
```

---

### Bước 2: Cấu hình PostgreSQL

Theo cấu hình mặc định trong `config/database.yml`, project kết nối PostgreSQL với thông số:
- **Host:** `127.0.0.1` (khi chạy Rails trên máy) | `host.docker.internal` (khi Sidekiq chạy trong Docker)
- **Port:** `5433` *(lưu ý: mặc định của Postgres thường là `5432`, bạn có thể đổi port Postgres sang `5433` hoặc ghi đè `POSTGRES_PORT=5432` trong `.env`)*
- **Username:** `postgres`
- **Password:** `123456` (hoặc đổi theo máy bạn trong `.env`)

#### Lưu ý quan trọng để Sidekiq trong Docker kết nối được PostgreSQL trên máy bạn:
Vì Sidekiq chạy trong container Docker (`docker-compose.yml`), nó sẽ gọi ra máy host qua `host.docker.internal`:
1. Mở file `postgresql.conf`, đảm bảo có dòng:
   ```conf
   listen_addresses = '*'
   ```
2. Mở file `pg_hba.conf`, cho phép kết nối từ dải mạng Docker (hoặc `0.0.0.0/0` cho môi trường local dev):
   ```conf
   host    all             all             0.0.0.0/0               scram-sha-256
   ```
3. Khởi động lại dịch vụ PostgreSQL sau khi sửa.

---

### Bước 3: Cấu hình Cloudflare R2 (Lưu trữ & Streaming HLS)

1. Đăng nhập **Cloudflare Dashboard** -> vào mục **R2 Object Storage**.
2. Tạo một **Bucket** mới (ví dụ: `phimhut-dev`).
3. Tạo **R2 API Token**:
   - Vào **R2** -> **Manage R2 API Tokens** -> **Create API token**.
   - Quyền (Permissions): **Object Read & Write** trên bucket vừa tạo.
   - Lưu lại **Access Key ID**, **Secret Access Key**, và **Jurisdiction-specific Endpoint** (dạng `https://<ACCOUNT_ID>.r2.cloudflarestorage.com`).
4. **Cấu hình CORS cho Bucket R2** *(bắt buộc để Frontend phát được video HLS `.ts` từ R2)*:
   - Vào **Bucket** -> **Settings** -> **CORS Policy** -> **Add CORS policy**:
   ```json
   [
     {
       "AllowedOrigins": [
         "http://localhost:5173",
         "http://127.0.0.1:5173"
       ],
       "AllowedMethods": [
         "GET",
         "PUT",
         "POST",
         "HEAD"
       ],
       "AllowedHeaders": [
         "*"
       ],
       "ExposeHeaders": [
         "ETag"
       ],
       "MaxAgeSeconds": 3600
     }
   ]
   ```

---

### Bước 4: Tạo file `.env`

Tạo file `.env` ở thư mục gốc `phimhut-backend/.env` (không commit file này lên Git) với nội dung mẫu sau:

```env
# --- DATABASE (PostgreSQL) ---
POSTGRES_USER=postgres
POSTGRES_PASSWORD=123456
POSTGRES_PORT=5433
DATABASE_HOST=127.0.0.1

# --- REDIS / SIDEKIQ ---
# Dùng khi chạy Rails trên máy host (Docker Sidekiq tự override thành redis://redis:6379/0)
REDIS_URL=redis://127.0.0.1:6379/0

# --- CLOUDFLARE R2 ---
R2_ACCESS_KEY_ID=your_r2_access_key_id
R2_SECRET_ACCESS_KEY=your_r2_secret_access_key
R2_ENDPOINT=https://<your_account_id>.r2.cloudflarestorage.com
R2_BUCKET_NAME=phimhut-dev

# --- TMDB API (dùng để import thông tin phim) ---
# Lấy tại https://www.themoviedb.org/settings/api (API Read Access Token)
TMDB_READ_ACCESS_TOKEN=your_tmdb_read_access_token
```

---

### Bước 5: Khởi tạo Database & Seed dữ liệu mẫu

Chạy các lệnh sau trong thư mục `phimhut-backend`:

```bash
bundle exec rails db:create
bundle exec rails db:migrate
bundle exec rails db:seed
```

Sau khi chạy `db:seed`, hệ thống sẽ tạo sẵn:
- **Tài khoản Admin:** `admin@phimhut.com` / mật khẩu `password123`
- **Tài khoản User:** `dongxuanduc2005@gmail.com` / mật khẩu `54321cc` (số dư `50.000`)
- Danh sách thể loại (`genres`) và **50 phim mẫu** (`movies`).

---

### Bước 6: Khởi động Docker (Redis & Sidekiq Worker)

Mở **Docker Desktop**, sau đó tại thư mục `phimhut-backend` chạy:

```bash
# Lần đầu tiên hoặc khi có thay đổi Gemfile / Dockerfile.dev:
docker compose up --build

# Các lần chạy sau:
docker compose up
```

> **Mẹo:** Có thể thêm `-d` (`docker compose up -d`) để chạy ngầm, sau đó xem log worker bằng:
> ```bash
> docker compose logs -f sidekiq
> ```
> Nếu dùng Linux, có thể cần thêm `extra_hosts: ["host.docker.internal:host-gateway"]` vào service `sidekiq` trong `docker-compose.yml` để container thấy được PostgreSQL trên máy host.

---

### Bước 7: Chạy Rails Server & Frontend

1. **Chạy Backend API** (mở terminal mới tại `phimhut-backend`):
   ```bash
   bundle exec rails s
   ```
   Kiểm tra server sống tại: `http://localhost:3000/up` hoặc `http://localhost:3000/api/v1/test`.

2. **Chạy Frontend** (mở terminal mới tại thư mục `phimhut-frontend`):
   ```bash
   npm install
   npm run dev
   ```
   Mở trình duyệt tại **`http://localhost:5173`**.

---

## 4. Các thao tác hay dùng khi phát triển & demo

### Import phim từ TMDB qua Rails Console
```bash
bundle exec rails c
```
```ruby
# Thay 299534 bằng TMDB ID của phim muốn lấy
MovieImporterService.new.import_by_tmdb_id(299534)
```

### Tạo tập mới và chạy job cắt video HLS
1. Upload file `.mp4` gốc lên R2 (ví dụ tại đường dẫn `episodes/<episode_id>/raw/source.mp4` hoặc dùng lại 1 file `.mp4` đã có trên R2).
2. Trong `bundle exec rails c`:
```ruby
movie = Movie.last
episode = movie.episodes.create!(season_number: 1, episode_number: 2, title: "Tập 2")

# Đẩy job vào Sidekiq (dùng file mặc định episodes/<id>/raw/source.mp4):
TranscodeVideoJob.perform_later(episode.id)

# Hoặc trỏ tới 1 file .mp4 có sẵn bất kỳ trên R2:
TranscodeVideoJob.perform_later(episode.id, "episodes/66/raw/source.mp4")
```
Theo dõi terminal Docker của `sidekiq` để xem tiến trình tải từ R2, FFmpeg cắt thành `360p` / `720p` / `1080p`, upload ngược lên R2 và tự động gắn `master.m3u8` vào `episode`.

---

## 5. Xử lý lỗi thường gặp (Troubleshooting)

- **Sidekiq trong Docker báo lỗi `PG::ConnectionBad` / không kết nối được Postgres:**
  - Kiểm tra lại PostgreSQL trên máy đã mở `listen_addresses = '*'` và `pg_hba.conf` chưa.
  - Kiểm tra đúng port (`5433` hay `5432`) trong `.env` và `docker-compose.yml`.
- **Trình duyệt không phát được video HLS (lỗi CORS ở console F12):**
  - Kiểm tra lại mục **CORS Policy** trên bucket Cloudflare R2 đã cho phép `http://localhost:5173` và method `GET` chưa.
- **Lỗi `R2_ACCESS_KEY_ID` / `TMDB_READ_ACCESS_TOKEN` bị thiếu:**
  - Kiểm tra file `.env` đã đặt đúng ở thư mục gốc `phimhut-backend/.env` chưa, sau khi sửa `.env` nhớ khởi động lại cả `rails s` và `docker compose restart sidekiq`.
