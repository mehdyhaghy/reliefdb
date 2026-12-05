class FaqCategoriesController < ApplicationController
  def index
    list
    render action: "list"
  end

  # In the order of the public FAQ (bug bash 261020-005).
  def list
    @faq_categories = FaqCategory.order(:position).includes(:faq_entries).to_a
  end

  def up
    FaqCategory.find(params[:id]).move_higher
    redirect_to action: "list"
  end

  def down
    FaqCategory.find(params[:id]).move_lower
    redirect_to action: "list"
  end

  def show
    @faq_category = FaqCategory.find(params[:id])
  end

  def new
    @faq_category = FaqCategory.new
  end

  def create
    @faq_category = FaqCategory.new(faq_category_params)
    if @faq_category.save
      flash[:notice] = t("controllers.faq_categories.created")
      redirect_to action: "list"
    else
      render action: "new"
    end
  end

  def edit
    @faq_category = FaqCategory.find(params[:id])
  end

  def update
    @faq_category = FaqCategory.find(params[:id])
    if @faq_category.update(faq_category_params)
      flash[:notice] = t("controllers.faq_categories.updated")
      redirect_to action: "list"
    else
      render action: "edit"
    end
  end

  def destroy
    category = FaqCategory.find(params[:id])
    # Its questions would vanish from the FAQ; move or delete them first.
    return redirect_to({ action: "edit", id: category }, alert: t("faq_categories.edit.delete_blocked", count: category.faq_entries.size)) if category.faq_entries.any?
    category.destroy
    redirect_to({ action: "list" }, notice: t("controllers.faq_categories.deleted", name: category.name))
  end
  private

  def faq_category_params
    params.require(:faq_category).permit(:name, :position)
  end
end
