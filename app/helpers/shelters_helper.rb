module SheltersHelper
  # Stored answers shown in the page's language (stored values stay in English).
  FEE_ANSWERS = { "Yes" => :answer_yes, "No" => :answer_no, "Unknown" => :answer_unknown }.freeze
  SERVICE_TERMS = { "Temporary" => :temporary, "Permanent" => :permanent, "Don't Know" => :dont_know }.freeze

  # A single editable input can offer existing values without a second control.
  def shelter_suggested_field(attribute, **options)
    values = Shelter.where.not(attribute => [ nil, "" ]).distinct.order(attribute).limit(200).pluck(attribute)
    list_id = "shelter_#{attribute}_suggestions"
    safe_join([
      text_field_tag("shelter[#{attribute}]", @shelter.public_send(attribute), **options, list: list_id),
      content_tag(:datalist, id: list_id) do
        safe_join(values.map { |value| tag.option(value: value) })
      end
    ])
  end

  def autoselect_location
    locations = Shelter.where.not(town: [ nil, "" ]).distinct.limit(200).pluck(:state, :region, :parish, :town)
    select_tag "suggested_location", options_for_select([ [ t("helpers.shelters.choose_location"), "" ] ] + locations.map { |location| [ location.compact.join(" / "), location.to_json ] }),
      data: { controller: "location-fill", action: "change->location-fill#fill" }
  end

  def region_or_state(shelter)
    shelter.region != "" ? region_link(shelter) : (shelter.state != "" ? "<I>(#{h(shelter.state)})</I>" : "")
  end

  def parish_or_region(shelter)
    shelter.parish != "" ? parish_link(shelter) : (shelter.region != "" ? "<I>(#{h(shelter.region)})</I>" : (shelter.state != "" ? "<I>(#{h(shelter.state)})</I>": ""))
  end

  def town_or_parish(shelter)
    shelter.town != "" ? h(shelter.town) : (shelter.parish != "" ? "<I>(#{h(shelter.country == "US" ? t("helpers.shelters.county", county: shelter.parish) : shelter.parish)})</I>" : (shelter.region != "" ? "<I>(#{h(shelter.region)})</I>" : (shelter.state != "" ? "<I>(#{h(shelter.state)})</I>" : "")))
  end

  def region_link(shelter)
      #    if shelter.state != ''
      #      link_to h(shelter.region), :state => shelter.state, :region => shelter.region
      #    else
      h(shelter.region)
    #    end
  end

  def parish_link(shelter)
      #    if shelter.state != ''
      #      link_to h(shelter.parish), :state => shelter.state, :parish => shelter.parish
      #    else
      h(shelter.parish)
    #    end
  end

  def state_link(shelter)
    h(shelter.state)
  end

  def fee_required(shelter)
    case shelter.is_fee_required
    when "Yes"
      out = t("helpers.shelters.fee_yes", amount: number_to_currency(shelter.fee_amount, locale: :en))
      out += t("helpers.shelters.fee_includes", details: shelter.fee_is_for) if shelter.fee_is_for
    when "N/A"
      out = nil
    else
      out = (key = FEE_ANSWERS[shelter.is_fee_required]) ? t("helpers.shelters.fee_answers.#{key}") : shelter.is_fee_required
    end
  end

  def temp_perm_service(shelter)
    return if shelter.temp_perm.nil?
    out = (key = SERVICE_TERMS[shelter.temp_perm]) ? t("helpers.shelters.service_terms.#{key}") : shelter.temp_perm.dup
    if shelter.temp_perm == "Temporary" and not shelter.planned_enddate.blank?
      out += t("helpers.shelters.ending", date: shelter.planned_enddate.to_s)
    end
    out
  end
end
