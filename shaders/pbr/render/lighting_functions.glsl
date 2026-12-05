// I4 physical constant-material functions only. No root program, resources,
// view uniform clone or exposure/alpha finishing. Parent root binds RGBA32F
// texture0/sampler0 + 64-byte UB6 and uses canonical ub0 view matrices/exposure.
// Row0 = 256 four-texel light records; cluster rows start at Y=1.

float lighting_pow5(float x) {
    return x*x*x*x*x;
}

vec2 lighting_f_ab(float pr, float nv) {
    vec4 r = pr*vec4(-1.0,-0.0275,-0.572,0.022)+vec4(1.0,0.0425,1.04,-0.04);
    float a = min(r.x*r.x,exp2(-9.28*nv))*r.x+r.y;
    return max(vec2(-1.04,1.04)*a+r.zw,vec2(0.00005));
}

vec3 lighting_half(vec3 n, vec3 v, vec3 l) {
    vec3 sum = v+l;
    return dot(sum,sum)>0.00000001 ? normalize(sum) : n;
}

vec4 lighting_representative_sphere(vec3 n, vec3 v, vec3 delta, float radius, float rough) {
    vec3 ray = reflect(-v,n);
    vec3 center_to_ray = max(dot(delta,ray),0.0001)*ray-delta;
    vec3 point = delta+center_to_ray*clamp(radius*inversesqrt(max(dot(center_to_ray,center_to_ray),0.00000001)),0.0,1.0);
    float a = min(1.0,rough+radius/(2.0*max(length(delta),0.0001)));
    return vec4(normalize(point),a);
}

// Includes NdotL, not illuminance. Exact preserved isotropic shader path
// (Burley + GGX correlated Smith + Schlick + DFG multiscatter compensation).
vec3 lighting_direct_brdf(vec3 n, vec3 v, vec3 l, vec3 base, float metallic, float perceptual_roughness, float reflectance, vec3 delta, float radius) {
    const float pi = 3.14159265358979323846;
    float m = clamp(metallic,0.0,1.0);
    float pr = clamp(perceptual_roughness,0.089,1.0);
    float rough = pr*pr;
    float nl = max(dot(n,l),0.0), nv = max(dot(n,v),0.0001);
    float diffuse_lh = max(dot(l,lighting_half(n,v,l)),0.0);
    vec3 spec_l = l;
    float brdf_rough = rough, intensity = 1.0;
    if (radius>0.0) {
        vec4 point = lighting_representative_sphere(n,v,delta,radius,rough);
        spec_l = point.xyz;
        intensity = pow(rough/max(point.w,0.0001),2.0);
        brdf_rough = mix(rough,point.w,1.0-pow(1.0-rough,4.0));
    }
    float spec_nl = max(dot(n,spec_l),0.0);
    if (spec_nl<=0.0 && nl<=0.0) return vec3(0.0);
    vec3 h = lighting_half(n,v,spec_l);
    float nh = max(dot(n,h),0.0), lh = max(dot(spec_l,h),0.0);
    float a2 = brdf_rough*brdf_rough;
    float k = brdf_rough/max(1.0-nh*nh+nh*nh*a2,0.000001);
    float D = k*k/pi;
    float Vis = 0.5/max(spec_nl*sqrt((nv-a2*nv)*nv+a2)+nv*sqrt((spec_nl-a2*spec_nl)*spec_nl+a2),0.000001);
    vec3 f0 = mix(vec3(0.16*reflectance*reflectance),base,m);
    float f90 = clamp(dot(f0,vec3(16.5)),0.0,1.0);
    vec3 F = f0+(vec3(f90)-f0)*lighting_pow5(1.0-lh);
    float fd90 = 0.5+2.0*rough*diffuse_lh*diffuse_lh;
    float fd = (1.0+(fd90-1.0)*lighting_pow5(1.0-nl))*(1.0+(fd90-1.0)*lighting_pow5(1.0-nv))/pi;
    vec2 fab = lighting_f_ab(pr,nv);
    vec3 compensation = vec3(1.0)+f0*(1.0/(fab.x+fab.y)-1.0);
    float solid_visibility = 1.0;
    if (radius>0.0) {
        float solid_angle = radius*radius/max(dot(delta,delta),0.0001);
        solid_visibility = clamp(spec_nl/max(spec_nl+solid_angle,0.0001),0.0,1.0);
    }
    return base*(1.0-m)*fd*nl+D*Vis*F*compensation*spec_nl*intensity*solid_visibility;
}

vec3 lighting_ambient_brdf(float nv, vec3 base, float metallic, float pr, float reflectance) {
    float m = clamp(metallic,0.0,1.0);
    vec3 f0 = mix(vec3(0.16*reflectance*reflectance),base,m);
    vec2 da = lighting_f_ab(1.0,max(nv,0.0001));
    vec2 sa = lighting_f_ab(clamp(pr,0.089,1.0),max(nv,0.0001));
    return base*(1.0-m)*da.x+da.y+(f0*sa.x+sa.y)*clamp(dot(f0,vec3(16.5)),0.0,1.0);
}

// p,d,r,s are the four texels at (light_index*4+[0..3],0).
// Caller must check 0 <= light_index < min(ambient_count.w,256) before fetching.
vec3 lighting_evaluate_light(vec4 p, vec4 d, vec4 r, vec4 s, vec3 position, vec3 n, vec3 v, vec3 base, float metallic, float pr, float reflectance) {
    vec3 l = d.xyz;
    float attenuation = 1.0;
    vec3 delta = p.xyz-position;
    if (p.w>0.5) {
        float dist2 = max(dot(delta,delta),0.0001);
        l = delta*inversesqrt(dist2);
        float x = dist2*d.w;
        float falloff = max(1.0-x*x,0.0);
        attenuation = falloff*falloff/dist2;
        if (p.w>1.5) {
            float cone = clamp(dot(-l,d.xyz)*r.w+s.x,0.0,1.0);
            attenuation *= cone*cone;
        }
    }
    return lighting_direct_brdf(n,v,l,base,metallic,pr,reflectance,delta,p.w>0.5 ? s.w : 0.0)*r.rgb*attenuation;
}

// lighting_cluster_cell returns the cluster of `position`: its cell
// (x from the left, y from the bottom, z slice from the near plane) and its
// index in the cluster rows, or ivec4(-1) when clustering is off or the
// position is outside the grid.
ivec4 lighting_cluster_cell(vec3 position, mat4 clip_from_world, mat4 view_from_world, vec4 grid, vec4 depth) {
    if (grid.w<0.5) return ivec4(-1);
    vec4 projected = clip_from_world*vec4(position,1.0);
    if (abs(projected.w)<0.00000001) return ivec4(-1);
    vec2 xy = clamp(projected.xy/projected.w*0.5+0.5,vec2(0.0),vec2(0.999999));
    float distance = -(view_from_world*vec4(position,1.0)).z;
    float z = depth.z>0.5 ? log(max(distance,depth.x)/depth.x)/log(depth.y/depth.x) : (distance-depth.x)/(depth.y-depth.x);
    ivec3 cell = ivec3(floor(vec3(xy,clamp(z,0.0,0.999999))*grid.xyz));
    int index = cell.x+int(grid.x)*(cell.y+int(grid.y)*cell.z);
    if (index<0 || index>=int(depth.w)) return ivec4(-1);
    return ivec4(cell,index);
}

// Returns the mask texel coordinate, with the required +1 row offset.
// Called only for local lights when grid.w != 0. Disabled/invalid => (-1,-1).
// Projected NDC avoids backend-dependent gl_FragCoord origins/viewport offsets.
ivec2 lighting_cluster_texel(int id, int count, vec3 position, mat4 clip_from_world, mat4 view_from_world, vec4 grid, vec4 depth) {
    if (id<0 || id>=count || id>=256 || grid.w<0.5) return ivec2(-1);
    ivec4 cell = lighting_cluster_cell(position,clip_from_world,view_from_world,grid,depth);
    if (cell.w<0) return ivec2(-1);
    int texel = cell.w*4+id/64;
    return ivec2(texel%1024,1+texel/1024);
}

// lighting_cluster_light_count counts the lights in a cluster's masks
// (the four texels of a cluster row entry, 16 bits a channel).
int lighting_cluster_light_count(vec4 m0, vec4 m1, vec4 m2, vec4 m3) {
    int n = 0;
    for (int c=0;c<4;c++) {
        n += bitCount(uint(m0[c]))+bitCount(uint(m1[c]))+bitCount(uint(m2[c]))+bitCount(uint(m3[c]));
    }
    return n;
}

// Each fetched channel is an EXACT numeric u16, not an IEEE float bitcast.
bool lighting_mask_contains(vec4 masks, int id, int count) {
    if (id<0 || id>=count || id>=256) return false;
    float word = masks[(id/16)%4];
    return mod(floor(word/exp2(float(id%16))),2.0)>0.5;
}
