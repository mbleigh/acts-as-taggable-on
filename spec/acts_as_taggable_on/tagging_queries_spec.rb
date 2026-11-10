require 'spec_helper'

RSpec.describe 'Creating taggings' do
  # Applications on load_defaults >= 5.0 validate the presence of a required
  # belongs_to, which loads the tag unless the tagging already holds it.
  before do
    @belongs_to_required = ActiveRecord::Base.belongs_to_required_by_default
    ActiveRecord::Base.belongs_to_required_by_default = true
    hide_const('ActsAsTaggableOn::Tagging')
    silence_warnings { load('lib/acts-as-taggable-on/tagging.rb') }
  end

  after do
    ActiveRecord::Base.belongs_to_required_by_default = @belongs_to_required
  end

  def tag_selects
    pattern = /\A\s*SELECT\b.*\bFROM\s+[`"]?#{ActsAsTaggableOn.tags_table}[`"]?(\s|\z)/im
    count = 0
    callback = lambda do |*, payload|
      count += 1 if payload[:name] != 'SCHEMA' && payload[:sql] =~ pattern
    end
    ActiveSupport::Notifications.subscribed(callback, 'sql.active_record') { yield }
    count
  end

  def existing_tags(count)
    Array.new(count) { |i| ActsAsTaggableOn::Tag.create!(name: "tag#{i}").name }
  end

  it 'does not load each tag again when tagging a record' do
    names = existing_tags(5)
    one = TaggableModel.create!(name: 'one')
    five = TaggableModel.create!(name: 'five')

    expect(tag_selects { five.update!(tag_list: names) })
      .to eq(tag_selects { one.update!(tag_list: names.first(1)) })
    expect(five.reload.tag_list).to match_array(names)
  end

  it 'does not load each tag again when tagging a record with a tenant' do
    names = existing_tags(5)
    one = TaggableModel.create!(name: 'one', tenant_id: 1)
    five = TaggableModel.create!(name: 'five', tenant_id: 1)

    expect(tag_selects { five.update!(tag_list: names) })
      .to eq(tag_selects { one.update!(tag_list: names.first(1)) })
    expect(five.taggings.reload.map(&:tenant).uniq).to eq(['1'])
  end

  it 'does not load each tag again when an owner tags a record' do
    names = existing_tags(5)
    user = User.create!
    one = TaggableModel.create!(name: 'one')
    five = TaggableModel.create!(name: 'five')

    expect(tag_selects { user.tag(five, with: names, on: :tags) })
      .to eq(tag_selects { user.tag(one, with: names.first(1), on: :tags) })
    expect(five.reload.all_tags_list).to match_array(names)
  end

  it 'keeps the taggings counter of every tag' do
    names = existing_tags(3)
    TaggableModel.create!(name: 'a', tag_list: names)
    TaggableModel.create!(name: 'b', tag_list: names.first(1))

    counts = ActsAsTaggableOn::Tag.where(name: names).order(:name).pluck(:taggings_count)
    expect(counts).to eq([2, 1, 1])
  end
end
