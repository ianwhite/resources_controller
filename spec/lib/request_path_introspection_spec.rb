require 'spec_helper'

module RequestPathIntrospectionSpec
  class Forum < ActiveRecord::Base; end
  
  class User < ActiveRecord::Base; end
  
  describe "RequestPathIntrospection" do
    before do
      @klass = Class.new(ActionController::Base)
      @controller = @klass.new
      allow(@controller).to receive(:controller_name).and_return('forums')
      allow(@controller).to receive(:controller_path).and_return('forums')
      @request = ActionDispatch::TestRequest.create
      @request.path = '/forums'
      allow(@controller).to receive(:request).and_return(@request)
    end
    
    describe "#rc_request_path" do
      it "should default to request.path" do
        expect(@controller.send(:rc_request_path)).to eq('/forums')
      end
      
      it "should honor a route-defined resource_path alias" do
        @request.path = '/'
        @request.path_parameters = Rails.application.routes.recognize_path('/', :method => :get)

        expect(@controller.send(:rc_request_path)).to eq('/forums')
      end

      it "should honor a route-defined alias over query parameters" do
        @request = ActionDispatch::Request.new(Rack::MockRequest.env_for(
          '/create_forum?resource_path=%2Ftags'
        ))
        @request.path_parameters = Rails.application.routes.recognize_path('/create_forum', :method => :get)
        allow(@controller).to receive(:request).and_return(@request)

        expect(@controller.send(:rc_request_path)).to eq('/forums')
      end

      it "should ignore query parameters that remove the enclosing resource" do
        @request = ActionDispatch::Request.new(Rack::MockRequest.env_for(
          '/account/forums/123.json?resource_path=%2Fforums'
        ))
        allow(@controller).to receive(:request).and_return(@request)

        expect(@controller.params[:resource_path]).to eq('/forums')
        expect(@controller.send(:rc_request_path)).to eq('/account/forums/123.json')
        expect(@controller.send(:nesting_request_path)).to eq('/account')
      end

      it "should ignore body parameters that remove the enclosing resource" do
        @request = ActionDispatch::Request.new(Rack::MockRequest.env_for(
          '/account/forums/123.json', :method => 'POST', :input => 'resource_path=%2Fforums',
          'CONTENT_TYPE' => 'application/x-www-form-urlencoded'
        ))
        allow(@controller).to receive(:request).and_return(@request)

        expect(@controller.params[:resource_path]).to eq('/forums')
        expect(@controller.send(:rc_request_path)).to eq('/account/forums/123.json')
        expect(@controller.send(:nesting_request_path)).to eq('/account')
      end

      it "should memoize the request path fallback" do
        expect(@controller.send(:rc_request_path)).to eq('/forums')
        @request.path = '/tags'
        expect(@controller.send(:rc_request_path)).to eq('/forums')
      end

      it "should memoize the route-defined alias" do
        @request.path_parameters[:resource_path] = '/forums'
        expect(@controller.send(:rc_request_path)).to eq('/forums')
        @request.path_parameters[:resource_path] = '/tags'
        @controller.params[:resource_path] = '/tags'
        expect(@controller.send(:rc_request_path)).to eq('/forums')
      end
    end
    
    describe "#nesting_request_path" do
      it "should remove the controller_name segment" do
        allow(@controller).to receive(:rc_request_path).and_return('/users/1/forums/2')
        expect(@controller.send(:nesting_request_path)).to eq('/users/1')
      end
      
      it "when resource_specification present, would remove that segment" do
        allow(@controller).to receive(:resource_specification).and_return(ResourcesController::Specification.new(:forum, :class => RequestPathIntrospectionSpec::Forum, :segment => 'foromas'))
        allow(@controller).to receive(:rc_request_path).and_return('/users/1/foromas/2')
        expect(@controller.send(:nesting_request_path)).to eq('/users/1')
      end
      
      it "should remove only the controller_name segment, when nesting is same name" do
        allow(@controller).to receive(:rc_request_path).and_return('/forums/1/forums/2')
        expect(@controller.send(:nesting_request_path)).to eq('/forums/1')
      end

      it "should remove the controller_name segment, even when id matches controller name" do
        allow(@controller).to receive(:rc_request_path).and_return('/forums/1/forums/forums.atom')
        expect(@controller.send(:nesting_request_path)).to eq('/forums/1')
      end

      it "should remove only the controller_name segment even when nesting is same name" do
        allow(@controller).to receive(:resource_specification).and_return(ResourcesController::Specification.new(:forum, :class => RequestPathIntrospectionSpec::Forum, :singleton => true))
        allow(@controller).to receive(:rc_request_path).and_return('/users/1/forum/forum.atom')
        expect(@controller.send(:nesting_request_path)).to eq('/users/1/forum')
      end

      it "should match the current segment literally, when it contains regexp characters" do
        allow(@controller).to receive(:resource_specification).and_return(ResourcesController::Specification.new(:forum, :class => RequestPathIntrospectionSpec::Forum, :segment => 'v1.0'))
        allow(@controller).to receive(:rc_request_path).and_return('/v1X0/2')
        expect(@controller.send(:nesting_request_path)).to eq('/v1X0/2')
      end

      it "should handle multibyte UTF-8 paths and consecutive matching segments" do
        allow(@controller).to receive(:rc_request_path).and_return('/café/forums/2')
        expect(@controller.send(:nesting_request_path)).to eq('/café')

        @controller.instance_variable_set(:@nesting_request_path, nil)
        allow(@controller).to receive(:rc_request_path).and_return('/日本語/forums')
        expect(@controller.send(:nesting_request_path)).to eq('/日本語')

        @controller.instance_variable_set(:@nesting_request_path, nil)
        allow(@controller).to receive(:rc_request_path).and_return('/ééééé/forums')
        expect(@controller.send(:nesting_request_path)).to eq('/ééééé')

        @controller.instance_variable_set(:@nesting_request_path, nil)
        allow(@controller).to receive(:rc_request_path).and_return('/日本語/forums/forums')
        expect(@controller.send(:nesting_request_path)).to eq('/日本語')

        @controller.instance_variable_set(:@nesting_request_path, nil)
        allow(@controller).to receive(:rc_request_path).and_return('/forums/forums/forums')
        expect(@controller.send(:nesting_request_path)).to eq('/forums')

        @controller.instance_variable_set(:@nesting_request_path, nil)
        allow(@controller).to receive(:resource_specification).and_return(ResourcesController::Specification.new(:forum, :class => RequestPathIntrospectionSpec::Forum, :segment => 'a/a'))
        allow(@controller).to receive(:rc_request_path).and_return('/日本語/a/a/a/a')
        expect(@controller.send(:nesting_request_path)).to eq('/日本語')

        @controller.instance_variable_set(:@nesting_request_path, nil)
        allow(@controller).to receive(:resource_specification).and_return(ResourcesController::Specification.new(:forum, :class => RequestPathIntrospectionSpec::Forum, :singleton => true, :segment => 'a/a'))
        allow(@controller).to receive(:rc_request_path).and_return('/x/a/a/a/a')
        expect(@controller.send(:nesting_request_path)).to eq('/x/a')
      end

      it "preserves the input when trimming an adjacent multibyte collection id" do
        allow(@controller).to receive(:current_segment).and_return('café')
        path = '/日本語/café/café.json'.freeze
        prefix = @controller.send(:remove_current_segment, path)
        expect(prefix << '/other').to eq('/日本語/other')
        expect(path).to eq('/日本語/café/café.json')
      end

      it "should return a fresh mutable string from remove_current_segment on no-match and byte-0 match" do
        unmatched = +'/other/1'
        res_unmatched = @controller.send(:remove_current_segment, unmatched)
        expect(res_unmatched).to eq('/other/1')
        expect(res_unmatched).not_to equal(unmatched)
        expect(res_unmatched.frozen?).to eq(false)

        matched = +'/forums/1'
        res_matched = @controller.send(:remove_current_segment, matched)
        expect(res_matched).to eq('')
        expect(res_matched.frozen?).to eq(false)
      end
      
      it "should remove any controller namespace" do
        allow(@controller).to receive(:controller_path).and_return('some/name/space/forums')
        allow(@controller).to receive(:rc_request_path).and_return('/some/name/space/users/1/secret/forums')
        expect(@controller.send(:nesting_request_path)).to eq('/users/1/secret')
      end
    end

    describe "when a named route helper called request_path is in the controller" do
      # `resources :requests` defines a public request_path helper, and Rails includes the
      # url_helpers module into controllers after resources_controller's modules, so the
      # helper wins the name lookup.  resources_controller must not depend on that name.
      before do
        shadow = Module.new do
          def request_path(*)
            raise "resources_controller called the route helper instead of reading the request path"
          end
        end
        @klass.send(:include, shadow)
      end

      it "should still read the path of the request" do
        allow(@controller.request).to receive(:path).and_return('/users/1/forums')
        expect(@controller.send(:rc_request_path)).to eq('/users/1/forums')
        expect(@controller.send(:nesting_request_path)).to eq('/users/1')
      end
    end
    
    it "#namespace_segments should return [] segments if NOT present in rc_request_path" do
      allow(@controller).to receive(:controller_path).and_return('some/name/space/forums')
      allow(@controller).to receive(:rc_request_path).and_return('/SAM/name/space/users/1/secret/forums')
      expect(@controller.send(:namespace_segments)).to eq([])
    end
    
    it "#namespace_segments should return namespace segments if present in rc_request_path" do
      allow(@controller).to receive(:controller_path).and_return('some/name/space/forums')
      allow(@controller).to receive(:rc_request_path).and_return('/some/name/space/users/1/secret/forums')
      expect(@controller.send(:namespace_segments)).to eq(['some', 'name', 'space'])
    end
    
    it "#namespace_segments should return a mutable empty array when controller_path matches controller_name" do
      segments = @controller.send(:namespace_segments)
      expect(segments).to eq([])
      segments << 'custom'
      expect(@controller.send(:namespace_segments)).to eq(['custom'])
    end

    describe "#nesting_segments" do
      it "should return [] without scanning params when nesting_request_path is empty" do
        @controller.params[:user_id] = '1'
        expect(@controller).not_to receive(:param_keys)
        expect(@controller.send(:nesting_segments)).to eq([])
      end

      describe "when params include :user_id" do
        before do
          @controller.params[:user_id] = '1'
        end
        
        it "and request path is '/users/1/forums', should return [{:segment => 'users', :singleton => false}]" do
          allow(@controller.request).to receive(:path).and_return('/users/1/forums')
          expect(@controller.send(:nesting_segments)).to eq([{:segment => 'users', :singleton => false}])
        end
        
        it "and request path is '/account/users/1/forums', should return [{:segment => 'account', :singleton => true}, {:segment => 'users', :singleton => false}]" do
          allow(@controller.request).to receive(:path).and_return('/account/users/1/forums')
          expect(@controller.send(:nesting_segments)).to eq([{:segment => 'account', :singleton => true}, {:segment => 'users', :singleton => false}])
        end
        
        describe "when controller has nesting for :user => 'muchachos'" do
          before do
            @klass.resources_controller_for :forums, :class => RequestPathIntrospectionSpec::Forum
            @klass.nested_in :user, :segment => "muchachos", :class => RequestPathIntrospectionSpec::User
          end
          
          it "and request path is '/muchachos/1/forums', should return [{:segment => 'muchachos', :singleton => false}]" do
            allow(@controller.request).to receive(:path).and_return('/muchachos/1/forums')
            expect(@controller.send(:nesting_segments)).to eq([{:segment => 'muchachos', :singleton => false}])
          end
        end
        
        describe "when enclosing resource has mapping for :user => 'muchachos'" do
          before do
            @klass.map_enclosing_resource :user, :segment => "muchachos", :class => RequestPathIntrospectionSpec::User
          end
          
          it "and request path is '/muchachos/1/forums', should return [{:segment => 'muchachos', :singleton => false}]" do
            allow(@controller.request).to receive(:path).and_return('/muchachos/1/forums')
            expect(@controller.send(:nesting_segments)).to eq([{:segment => 'muchachos', :singleton => false}])
          end
        end
      end
    end
  
    describe "#segment_for_key" do
      describe "when controller has map {:user, :singleton => true}" do
        before do
          @klass.resources_controller_for :forums, :class => RequestPathIntrospectionSpec::Forum
          @klass.map_enclosing_resource :user, :singleton => true, :class => RequestPathIntrospectionSpec::User
        end
        
        it "('user_id') should return 'users'" do
          expect(@controller.send(:segment_for_key, 'user_id')).to eq('users')
        end
      end

      describe "when a subclass overrides a mapped enclosing resource key" do
        before do
          @klass.map_enclosing_resource :user, :segment => 'peeps', :key => 'old_user_id', :class => RequestPathIntrospectionSpec::User
          @subklass = Class.new(@klass) do
            map_enclosing_resource :user, :segment => 'peeps', :key => 'new_user_id', :class => RequestPathIntrospectionSpec::User
          end
          @subcontroller = @subklass.new
        end

        it "should stay in sync with overridden, reassigned, mutated, and duck-typed mappings" do
          expect(@subcontroller.send(:segment_for_key, 'new_user_id')).to eq('peeps')
          expect(@subcontroller.send(:segment_for_key, 'old_user_id')).to eq('old_users')
          expect(@controller.send(:segment_for_key, 'old_user_id')).to eq('peeps')

          duck_spec = Struct.new(:key, :segment).new('duck_id', 'ducks_custom')
          @subklass.resource_specification_map = { 'ducks_custom' => duck_spec }
          expect(@subcontroller.send(:segment_for_key, 'duck_id')).to eq('ducks_custom')

          duck_spec2 = Struct.new(:key, :segment).new('other_id', 'others_custom')
          @subklass.resource_specification_map['others_custom'] = duck_spec2
          expect(@subcontroller.send(:segment_for_key, 'other_id')).to eq('others_custom')

          allow(@subcontroller).to receive(:specifications).and_return([Struct.new(:key, :segment).new('spec_id', 'spec_seg')])
          expect(@subcontroller.send(:segment_for_key, 'spec_id')).to eq('spec_seg')
        end
      end
    end
  end
end
