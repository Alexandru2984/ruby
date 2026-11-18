# Personal activity for the stats page, computed in the app's time zone from
# a bounded window (bookmark counts are capped per account).
class ReadingInsights
  WEEKS = 15
  STREAK_WINDOW = 366.days

  Day = Struct.new(:date, :saved, :read, keyword_init: true) do
    def total = saved + read
    def future? = date > Date.current
  end

  attr_reader :today

  def initialize(user, today: Date.current)
    @user = user
    @today = today
  end

  # Weeks (Monday first) ending with the current week, oldest first.
  def calendar
    @calendar ||= begin
      first = (today - (WEEKS - 1).weeks).beginning_of_week
      saved = daily_counts(:created_at, first)
      read = daily_counts(:read_at, first)
      (first..today.end_of_week).each_slice(7).map do |week|
        week.map { |date| Day.new(date: date, saved: saved.fetch(date, 0), read: read.fetch(date, 0)) }
      end
    end
  end

  def busiest_day_total
    calendar.flatten.map(&:total).max.to_i
  end

  # 0 (none) .. 4 (busiest), relative to the busiest day shown.
  def level(day)
    return 0 if day.total.zero?
    max = [ busiest_day_total, 1 ].max
    (day.total * 4.0 / max).ceil.clamp(1, 4)
  end

  # Consecutive days with at least one read, ending today (or yesterday if
  # nothing has been read yet today, so the streak isn't "lost" at midnight).
  def streak
    days = read_dates(today - STREAK_WINDOW)
    cursor = days.include?(today) ? today : today - 1
    count = 0
    while days.include?(cursor)
      count += 1
      cursor -= 1
    end
    count
  end

  def saved_this_week = calendar.last.sum(&:saved)
  def read_this_week = calendar.last.sum(&:read)

  def oldest_unread
    @user.bookmarks.active.unread.awake.order(:created_at, :id).first
  end

  private
    def daily_counts(column, since)
      @user.bookmarks.where(column => since.beginning_of_day..).pluck(column)
           .map { |time| time.in_time_zone.to_date }.tally
    end

    def read_dates(since)
      @user.bookmarks.where(read_at: since.beginning_of_day..).pluck(:read_at).map { |time| time.in_time_zone.to_date }.to_set
    end
end
