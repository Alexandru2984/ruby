require "test_helper"

class ReadingInsightsTest < ActiveSupport::TestCase
  setup do
    @user = users(:one)
    @user.bookmarks.update_all(read_at: nil)
  end

  def read_on(*days_ago)
    days_ago.each_with_index do |ago, index|
      @user.bookmarks.create!(url: "https://streak-#{ago}-#{index}.example/", read_at: ago.days.ago.change(hour: 12))
    end
  end

  test "streak counts consecutive reading days and survives an unread today" do
    travel_to Time.zone.local(2026, 11, 18, 18) do
      read_on(1, 2, 3, 5)
      assert_equal 3, ReadingInsights.new(@user).streak
      read_on(0)
      assert_equal 4, ReadingInsights.new(@user).streak
    end
  end

  test "no reads means no streak" do
    assert_equal 0, ReadingInsights.new(@user).streak
  end

  test "calendar covers whole weeks with saves and reads per day" do
    travel_to Time.zone.local(2026, 11, 18, 18) do
      read_on(0, 0)
      insights = ReadingInsights.new(@user)
      assert_equal ReadingInsights::WEEKS, insights.calendar.size
      assert insights.calendar.all? { |week| week.size == 7 && week.first.date.monday? }
      today = insights.calendar.flatten.find { |day| day.date == Date.current }
      assert_equal 2, today.read
      assert_operator today.saved, :>=, 2
      assert_equal 4, insights.level(today)
      assert_equal 2, insights.read_this_week
    end
  end

  test "only the account's own activity is counted" do
    users(:two).bookmarks.create!(url: "https://other-reader.example/", read_at: Time.current)
    assert_equal 0, ReadingInsights.new(@user).read_this_week
  end
end
