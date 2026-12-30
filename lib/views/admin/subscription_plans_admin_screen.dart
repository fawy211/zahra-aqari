import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:intl/intl.dart';

class SubscriptionPlansAdminScreen extends StatefulWidget {
 const SubscriptionPlansAdminScreen({super.key});
 @override State<SubscriptionPlansAdminScreen> createState()=>_SubscriptionPlansAdminScreenState();
}
class _SubscriptionPlansAdminScreenState extends State<SubscriptionPlansAdminScreen> {
 final db=Supabase.instance.client; bool loading=true; String? error; List<Map<String,dynamic>> plans=[];
 @override void initState(){super.initState();load();}
 Future<void> load() async {
  setState(() { loading = true; error = null; });
  try { final rows=await db.rpc('wallet_admin_list_subscription_plans'); if(mounted)setState(()=>plans=List<Map<String,dynamic>>.from(rows as List));}
  catch(e){if(mounted)setState(()=>error=e.toString());}
  finally{if(mounted)setState(()=>loading=false);}
 }
 Future<void> editPlan([Map<String,dynamic>? plan]) async {
  final f=Map<String,dynamic>.from(plan?['features'] as Map? ?? {});
  final name=TextEditingController(text:plan?['name']?.toString()??'');
  final price=TextEditingController(text:plan?['price']?.toString()??'0');
  final days=TextEditingController(text:plan?['duration_days']?.toString()??'30');
  final ads=TextEditingController(text:f['max_ads_per_month']?.toString()??'1');
  final video=TextEditingController(text:f['max_video_duration']?.toString()??'60');
  final desc=TextEditingController(text:f['description']?.toString()??'');
  final details=TextEditingController(text:f['details'] is List?(f['details'] as List).join('\n'):'');
  bool active=plan?['is_active']!=false; final key=GlobalKey<FormState>();
  final save=await showDialog<bool>(context:context,builder:(ctx)=>StatefulBuilder(builder:(ctx,refresh)=>AlertDialog(
   title:Text(plan==null?'إضافة باقة':'تعديل الباقة'),
   content:SizedBox(width:460,child:SingleChildScrollView(child:Form(key:key,child:Column(mainAxisSize:MainAxisSize.min,children:[
    TextFormField(controller:name,decoration:const InputDecoration(labelText:'اسم الباقة'),validator:(v)=>v==null||v.trim().length<2?'أدخل اسم الباقة':null),
    TextFormField(controller:price,keyboardType:const TextInputType.numberWithOptions(decimal:true),decoration:const InputDecoration(labelText:'السعر بالجنيه'),validator:(v){final n=num.tryParse(v??'');return n==null||n<0?'السعر غير صالح':null;}),
    TextFormField(controller:days,keyboardType:TextInputType.number,decoration:const InputDecoration(labelText:'مدة الباقة بالأيام'),validator:(v){final n=int.tryParse(v??'');return n==null||n<1||n>3650?'المدة من يوم إلى 3650 يوماً':null;}),
    TextFormField(controller:ads,keyboardType:TextInputType.number,decoration:const InputDecoration(labelText:'حد الإعلانات (0 = غير محدود)'),validator:(v)=>int.tryParse(v??'')==null?'أدخل رقماً صحيحاً':null),
    TextFormField(controller:video,keyboardType:TextInputType.number,decoration:const InputDecoration(labelText:'أقصى مدة فيديو بالثواني (0 = بدون فيديو)'),validator:(v)=>int.tryParse(v??'')==null?'أدخل رقماً صحيحاً':null),
    TextFormField(controller:desc,maxLines:2,decoration:const InputDecoration(labelText:'وصف الباقة')),
    TextFormField(controller:details,maxLines:4,decoration:const InputDecoration(labelText:'تفاصيل ومميزات إضافية (كل ميزة في سطر)')),
    SwitchListTile(value:active,contentPadding:EdgeInsets.zero,title:const Text('الباقة متاحة للمستخدمين'),onChanged:(v)=>refresh(()=>active=v)),
   ])))),
   actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('إلغاء')),ElevatedButton(onPressed:(){if(key.currentState!.validate())Navigator.pop(ctx,true);},child:const Text('حفظ'))],
  )));
  if(save!=true)return;
  final featureData=<String,dynamic>{...f,'max_ads_per_month':int.parse(ads.text),'max_video_duration':int.parse(video.text),'description':desc.text.trim(),'details':details.text.split('\n').map((s)=>s.trim()).where((s)=>s.isNotEmpty).toList()};
  try{
   await db.rpc('wallet_admin_save_subscription_plan',params:{'p_id':plan?['id'],'p_name':name.text.trim(),'p_price':num.parse(price.text),'p_duration_days':int.parse(days.text),'p_features':featureData,'p_is_active':active});
   if(mounted)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('تم حفظ الباقة')));
   await load();
  }catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('تعذر حفظ الباقة: $e')));}
 }
 @override Widget build(BuildContext context){
  final money=NumberFormat('#,##0.##','en');
  return Scaffold(appBar:AppBar(title:const Text('إدارة الباقات والأسعار'),backgroundColor:const Color(0xFF003366),foregroundColor:Colors.white,actions:[IconButton(onPressed:load,icon:const Icon(Icons.refresh))]),
   floatingActionButton:FloatingActionButton.extended(onPressed:()=>editPlan(),icon:const Icon(Icons.add),label:const Text('إضافة باقة')),
   body:loading?const Center(child:CircularProgressIndicator()):error!=null?Center(child:Padding(padding:const EdgeInsets.all(20),child:Text('تعذر تحميل الباقات: $error',textAlign:TextAlign.center))):plans.isEmpty?const Center(child:Text('لا توجد باقات')):ListView.builder(padding:const EdgeInsets.all(12),itemCount:plans.length,itemBuilder:(context,i){
    final p=plans[i];final f=Map<String,dynamic>.from(p['features'] as Map? ?? {});final extra=f['details'] is List?(f['details'] as List).join(' • '):'';
    return Card(child:ListTile(title:Text(p['name']?.toString()??'',style:const TextStyle(fontWeight:FontWeight.bold)),
     subtitle:Text('${money.format(p['price'])} ج.م • ${p['duration_days']} يوم • ${p['is_active']==true?'مفعلة':'متوقفة'}\n${f['description']??''}\nالإعلانات: ${f['max_ads_per_month']??'—'} • الفيديو: ${f['max_video_duration']??'—'} ثانية${extra.toString().isEmpty?'':'\n$extra'}'),
     isThreeLine:true,trailing:IconButton(icon:const Icon(Icons.edit_outlined),onPressed:()=>editPlan(p))));
   }));
 }
}
