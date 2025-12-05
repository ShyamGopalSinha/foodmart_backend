start_time = Time.now
threads = []
5.times  do |i|
  threads << Thread.new do
    sleep(0.2)
  end
end
threads.each(&:join)
end_time = Time.now
elapsed_time = end_time - start_time
puts "Elapsed time: #{elapsed_time} seconds"