# Stream từng chunk dữ liệu từ R2 và giới hạn tốc độ gửi về client (bóp băng thông)
# để mô phỏng trải nghiệm mạng chậm/lag cho phim chưa kích hoạt VIP Mode.
class ThrottledSegmentStreamer
  DEFAULT_BYTES_PER_SECOND = 25 * 1024 # ~25 KB/s
  CHUNK_SIZE = 8 * 1024                 # 8 KB mỗi lần ghi ra response

  def initialize(storage: R2StorageService.new, bytes_per_second: default_bytes_per_second)
    @storage = storage
    @bytes_per_second = [bytes_per_second.to_i, 1].max
  end

  def stream(key, yielder)
    started_at = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    bytes_sent = 0

    @storage.stream_object(key) do |chunk|
      offset = 0
      while offset < chunk.bytesize
        slice = chunk.byteslice(offset, CHUNK_SIZE)
        yielder << slice
        offset += slice.bytesize
        bytes_sent += slice.bytesize

        expected_elapsed = bytes_sent.to_f / @bytes_per_second
        actual_elapsed = Process.clock_gettime(Process::CLOCK_MONOTONIC) - started_at
        delay = expected_elapsed - actual_elapsed
        sleep(delay) if delay > 0
      end
    end
  end

  private

  def default_bytes_per_second
    ENV.fetch("FREE_STREAM_BYTES_PER_SEC", DEFAULT_BYTES_PER_SECOND).to_i
  end
end
