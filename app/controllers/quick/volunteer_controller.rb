class Quick::VolunteerController < ApplicationController
  def index
    redirect_to action: "categories"
  end

  def categories
    @items = Category.find_by("LOWER(name) = ?", "volunteers")&.items || Item.none
  end

  def list
    category = Category.find_by("LOWER(name) = ?", "volunteers")
    redirect_to controller: "/conditions", action: "list", category: category&.id || "All", item: params[:id] || "All", avail_need: "Need"
  end
end
