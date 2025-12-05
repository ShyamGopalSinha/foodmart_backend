def longest_sequence(arr)
  return 0 if arr.empty?

  num_set = arr.to_set
  longest_streak = 0

  num_set.each do |num|
    # Only start counting if 'num' is the start of a sequence
    if !num_set.include?(num - 1)
      current_num = num
      current_streak = 1

      while num_set.include?(current_num + 1)
        current_num += 1
        current_streak += 1
      end

      longest_streak = [longest_streak, current_streak].max
    end
  end

  p longest_streak
end
longest_sequence([100, 4, 200, 1, 3, 2]) # => 4 (sequence: 1, 2, 3, 4)