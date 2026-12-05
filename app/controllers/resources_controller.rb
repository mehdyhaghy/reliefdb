class ResourcesController < ApplicationController
  def index
    list
    render action: "list"
  end

  def list
    @page = [ params[:page].to_i, 1 ].max
    per_page = (params[:linesperpage].presence || 20).to_i.clamp(1, 100)
    columns = %w[resources.name resources.kind resources.notes]
    query = Resource.all
    GridFilters.clauses(params[:grid_filters], columns).each { |clause| query = query.where(clause) }
    @records = query.count
    @has_next = @records > @page * per_page
    @resources = query.order(:id).limit(per_page).offset((@page - 1) * per_page)
  end

  def show
    @resource = Resource.find(params[:id])
  end

  def new
    @resource = Resource.new
  end

  def create
    @resource = Resource.new(resource_params)
    @resource.updated_by_user = current_user
    if @resource.save
      flash[:notice] = t("resources.controller.created")
      redirect_to action: "list"
    else
      render action: "new"
    end
  end

  def edit
    @resource = Resource.find(params[:id])
  end

  def update
    @resource = Resource.find(params[:id])
    @resource.updated_by_user = current_user
    if @resource.update(resource_params)
      flash[:notice] = t("resources.controller.updated")
      redirect_to action: "show", id: @resource
    else
      render action: "edit"
    end
  end

  def destroy
    Resource.find(params[:id]).destroy
    redirect_to action: "list"
  end
  private

  def resource_params
    params.require(:resource).permit(:name, :kind, :notes)
  end
end
