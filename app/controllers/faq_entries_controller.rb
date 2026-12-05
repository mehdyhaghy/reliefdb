class FaqEntriesController < ApplicationController
  def index
    list
    render action: "list"
  end

  # Grouped by category in the order of the public FAQ (bug bash 261020-005); entries whose
  # category is gone are listed last so they can be moved or deleted.
  def list
    @categories = FaqCategory.order(:position).includes(:faq_entries)
    @uncategorized = FaqEntry.where.not(faq_category_id: FaqCategory.select(:id)).order(:position).to_a
  end

  def show
    @faq_entry = FaqEntry.find(params[:id])
  end

  def up
    @faq_entry = FaqEntry.find(params[:id])
    @faq_entry.move_higher
    redirect_to list_faq_entries_path(anchor: "faq-entry-#{@faq_entry.id}")
  end

  def down
    @faq_entry = FaqEntry.find(params[:id])
    @faq_entry.move_lower
    redirect_to list_faq_entries_path(anchor: "faq-entry-#{@faq_entry.id}")
  end

  def new
    @faq_entry = FaqEntry.new
  end

  def create
    @faq_entry = FaqEntry.new(faq_entry_params)
    if @faq_entry.save
      flash[:notice] = t("controllers.faq_entries.created")
      redirect_to action: "list"
    else
      render action: "new"
    end
  end

  def edit
    @faq_entry = FaqEntry.find(params[:id])
  end

  def update
    @faq_entry = FaqEntry.find(params[:id])
    if @faq_entry.update(faq_entry_params)
      flash[:notice] = t("controllers.faq_entries.updated")
      redirect_to action: "list"
    else
      render action: "edit"
    end
  end

  def destroy
    entry = FaqEntry.find(params[:id]).destroy
    redirect_to({ action: "list" }, notice: t("controllers.faq_entries.deleted", title: entry.title))
  end
  private

  def faq_entry_params
    params.require(:faq_entry).permit(:title, :text, :faq_category_id, :position, :highlighted)
  end
end
