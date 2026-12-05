namespace :text do
  desc "Repair legacy encoding damage in stored text (DRY_RUN=1 to preview, SAMPLES=n to show examples)"
  task repair_encoding: :environment do
    dry_run = ENV["DRY_RUN"] == "1"
    samples = ENV.fetch("SAMPLES", "3").to_i
    counts = Hash.new(0)
    shown = Hash.new(0)
    ActiveRecord::Base.transaction do
      TextEncodingRepair.each_change do |model, id, column, before, after|
        key = "#{model.table_name}.#{column}"
        counts[key] += 1
        if shown[key] < samples
          shown[key] += 1
          at = before.each_char.zip(after.each_char).index { |a, b| a != b } || 0
          puts "#{key} ##{id}: #{before[[ at - 25, 0 ].max, 60].inspect}\n  -> #{after[[ at - 25, 0 ].max, 60].inspect}"
        end
        model.where(id: id).update_all(column => after) unless dry_run
      end
      raise ActiveRecord::Rollback if dry_run
    end
    puts "#{dry_run ? 'Would repair' : 'Repaired'} #{counts.values.sum} values: #{counts.sort.to_h}"
  end
end
