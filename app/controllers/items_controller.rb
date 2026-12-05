class ItemsController < ApplicationController
  include TableController
  helper :shelters

  # cache_sweeper is deprecated in modern Rails


  def index
    redirect_to action: "list"
  end

  def list
    @title = t("items_controller.list_title")
    # Opens on the item list; the category tree is one click away (or opened at a category).
    if params[:view] == "categories" || params[:id].present?
      @tree_categories = Category.visible_to(current_user).left_joins(:items).select("categories.*, COUNT(items.id) AS item_count").group("categories.id").order("categories.name")
    end
    store_location
  end

  def expand
    category = Category.visible_to(current_user).find(params[:id])
    render partial: "tree_items", locals: { items: category.items.order("upper(items.name)") }
  end

  def self.default_hidecols
    [ 2, 3, 5, 10 ]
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
    # Redirect to conditions list with item filter in URL
    redirect_to controller: "conditions", action: "list", item: params[:id]
  end

  def new
    @item = Item.new
    @title = t("items_controller.new_title")
  end

  def create
    @item = Item.new(item_params)
    pcategories = params[:categories] || []
    pcategories.each { |k, v|
      if v == "1"
        @item.categories << Category.find_by_id(k.to_i)
      end
    }
    @item.set_updated_by current_user
    if @item.save
      flash[:notice] = t("items_controller.created")
      redirect_back_or_default action: "list"
    else
      render action: "new"
    end
  end

  def edit
    @item = Item.find(params[:id])
    # "Rename item" from a record or a list comes back there after saving (bug bash 261017-010).
    if (@back = safe_return_path(params[:return_to]))
      session[:return_to] = @back
    end
    @title = t("items_controller.edit_title", name: @item.name)
  end

  def update
    @item = Item.find(params[:id])
    pcategories = params[:categories] || []
    categories = []
    pcategories.each { |k, v|
      if v == "1"
        categories << Category.find_by_id(k.to_i)
      end
    }
    @item.categories = categories
    @item.set_updated_by current_user
    if @item.update(item_params)
      flash[:notice] = t("items_controller.updated")
      redirect_back_or_default action: "show", id: @item
    else
      render action: "edit"
    end
  end

  # Admin only: archives the item (hidden from the site until brought back online).
  def destroy
    item = Item.find(params[:id])
    item.archive!(current_user)
    redirect_to({ action: "list" }, notice: t("items_controller.archived", name: item.name))
  end
  private

  def item_params
    params.require(:item).permit(:name, :notes, :qty_per_pallet)
  end
end
