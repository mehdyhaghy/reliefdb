class CategoriesController < ApplicationController
  include TableController
  helper :shelters


  def index
    list
    render action: "list"
  end

  def list
    @title = t("categories_controller.list_title")
    @categories = Category.visible_to(current_user).order("upper(name)")
    store_location
  end

  def self.default_hidecols
    [ 2, 3, 5 ]
  end
  def self.tableid
    "item_condition_list"
  end
  def self.hidecolname
    "item_conditions_hidecols"
  end
  def self.cols
    Condition::COLS
  end
  def self.sortclass
    Condition
  end

  def show
    return head(:not_found) unless Category.visible_to(current_user).exists?(params[:id].to_i)
    # Redirect to conditions list with category filter in URL
    redirect_to controller: "conditions", action: "list", category: params[:id].to_i, item: "All"
  end

  def admin
    @categories = Category.visible_to(current_user).order("upper(name)")
  end

  def new
    @category = Category.new
    @title = t("categories_controller.new_title")
  end

  def create
    @category = Category.new(category_params)
    pitems = params[:items] || []
    pitems.each { |k, v|
      if v == "1"
        @category.items << Item.find_by_id(k.to_i)
      end
    }
    @category.set_updated_by current_user
    if @category.save
      flash[:notice] = t("categories_controller.created")
      redirect_to action: "list"
    else
      render action: "new"
    end
  end

  def edit
    @category = Category.find(params[:id])
    @title = t("categories_controller.edit_title", name: @category.name)
  end

  def update
    @category = Category.find(params[:id])
    pitems = params[:items] || []
    items = []
    pitems.each { |k, v|
      if v == "1"
  items << Item.find_by_id(k.to_i)
      end
    }
    @category.items = items
    @category.set_updated_by current_user
    if @category.update(category_params)
      flash[:notice] = t("categories_controller.updated")
      redirect_back_or_default action: "show", id: @category
    else
      render action: "edit"
    end
  end

  def destroy
    Category.find(params[:id]).destroy
    redirect_to action: "list"
  end
  private

  def category_params
    params.require(:category).permit(:name, :notes)
  end
end
