# frozen_string_literal: true

# Run with: bundle exec ruby -Ispec benchmark/routing.rb
require 'spec_helper'

def measure(label, &work)
  n = 30_000
  1_000.times(&work)
  samples = 5.times.map do
    GC.start
    allocated = GC.stat(:total_allocated_objects)
    start = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    n.times(&work)
    elapsed = Process.clock_gettime(Process::CLOCK_MONOTONIC) - start
    [elapsed * 1e9 / n, (GC.stat(:total_allocated_objects) - allocated).fdiv(n)]
  end
  printf "%-30s %8.0f ns/call %6.2f objects/call\n", label, *samples.sort[2]
end

puts "#{RUBY_DESCRIPTION}, Rails #{Rails.version}, warmed helpers, median of 5 runs"
forums = ForumsController.new
forums.request = ActionDispatch::TestRequest.create
forums.resource = Forum.new(id: 1)
tags = TagsController.new
tags.request = forums.request
tags.resource = Tag.new(id: 2)
tags.send(:add_enclosing_resource, forums.resource, name: 'forum')

measure('route predicate miss') { forums.resource_named_route_helper_method?(:not_a_route) }
measure('top-level collection') { forums.resources_path }
measure('top-level member') { forums.resource_path }
measure('nested member') { tags.resource_path }
measure('explicit enclosing member') { tags.enclosing_resource_path(9) }
tags.send(:add_enclosing_resource, Post.new(id: 3), name: 'post')
measure('deeply nested member') { tags.resource_path(9) }
measure('explicit enclosing (deep)') { tags.enclosing_resource_path(9, 8) }

%w[/forums/1 /users/1/forums/2 /users/1/forums/forums /日本語/forums].each do |path|
  measure(path) { forums.send(:remove_current_segment, path) }
end

keys = %w[forum_id post_id]
tags.class.map_enclosing_resource(:forum, class: Forum)
tags.class.map_enclosing_resource(:post, class: Post)
measure('mixed nesting segments') do
  tags.send(:segments_for_path_and_keys, '/account/forums/1/posts/2', keys)
end
