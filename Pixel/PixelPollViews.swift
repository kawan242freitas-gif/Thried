import SwiftUI
import UIKit

// A single vector composition instead of two translucent SF Symbols.
// The foreground circle has a thin, opaque knockout in the bubble color,
// so the rear check and the overlapping fills never bleed through.
private struct PixelPollSelectionGlyph:View {
    let multiple:Bool
    let ink:Color
    let background:Color
    private let diameter:CGFloat=10.8
    private let shift:CGFloat=7.2
    var body:some View{
        ZStack(alignment:.leading){
            disc
            if multiple{
                Circle().fill(background)
                    .frame(width:diameter+1.6,height:diameter+1.6)
                    .offset(x:shift-0.8)
                disc.offset(x:shift)
            }
        }.frame(width:multiple ? diameter+shift:diameter,height:diameter+1.6,alignment:.leading)
    }
    private var disc:some View{
        ZStack{
            Circle().fill(ink)
            Path{p in
                p.move(to:CGPoint(x:diameter*0.25,y:diameter*0.51))
                p.addLine(to:CGPoint(x:diameter*0.43,y:diameter*0.68))
                p.addLine(to:CGPoint(x:diameter*0.75,y:diameter*0.30))
            }.stroke(background,style:StrokeStyle(lineWidth:1.05,lineCap:.round,lineJoin:.round))
        }.frame(width:diameter,height:diameter)
    }
}

// The displayed votes are the local profile's actual choices; the app does
// not synthesize voters, remote counts or a delivery state.
struct PixelPollBubble<TimeLabel:View>:View {
    let poll:PixelPollMetadata
    let width:CGFloat
    let ink:Color
    let secondary:Color
    let fill:Color
    let profileInitials:String
    let profilePhoto:Data?
    let avatarIndex:Int
    let canVote:Bool
    let canInspect:Bool
    let onVote:(Int)->Void
    let onShowVotes:()->Void
    var passive:Bool=false
    @ViewBuilder let timeLabel:()->TimeLabel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body:some View{
        if !passive,let deadline=poll.closesAt{
            PixelDeadlineView(deadline:deadline){now in pollBody(now:now)}
        }else{pollBody(now:Date())}
    }

    private func pollBody(now:Date)->some View{
        let closed=poll.isClosed(at:now)
        return VStack(alignment:.leading,spacing:0){
            Text(poll.question).font(.body.weight(.semibold))
                .foregroundStyle(ink).fixedSize(horizontal:false,vertical:true)
                .accessibilityAddTraits(.isHeader)
                .padding(.bottom,5)
            HStack(alignment:.top,spacing:5){
                PixelPollSelectionGlyph(multiple:poll.multiple != false,ink:secondary,background:fill)
                    .padding(.top,1)
                    .accessibilityHidden(true)
                Text(poll.multiple==false ? "Selecione uma opção":"Selecione uma ou mais opções")
                    .font(.footnote).fixedSize(horizontal:false,vertical:true)
            }.foregroundStyle(secondary)
                .padding(.bottom,8)
            if let deadline=poll.closesAt{
                Label(closed ? "Enquete encerrada":"Encerra "+deadline.formatted(date:.abbreviated,time:.shortened),
                    systemImage:closed ? "lock.fill":"clock")
                    .font(.caption).foregroundStyle(secondary).padding(.bottom,6)
                    .accessibilityElement(children:.combine)
            }
            VStack(spacing:3){
                ForEach(poll.options.indices,id:\.self){index in
                    option(index,closed:closed)
                }
            }
            timeLabel().frame(maxWidth:.infinity,alignment:.trailing)
                .padding(.top,8).padding(.bottom,5)
            Rectangle().fill(ink.opacity(0.17)).frame(height:1/UIScreen.main.scale)
                .padding(.horizontal,-12)
                .accessibilityHidden(true)
            Button(action:onShowVotes){
                Text("Mostrar votos").font(.body).foregroundStyle(poll.hasVotes ? ink:secondary)
                    .frame(maxWidth:.infinity,minHeight:44)
                    .contentShape(Rectangle())
            }.buttonStyle(.plain)
                .disabled(!poll.hasVotes || !canInspect)
                .accessibilityHint(poll.hasVotes ? "Abre a lista dos votos locais":"Vote em uma opção primeiro")
                .padding(.bottom,-5)
        }.frame(width:width,alignment:.leading)
            .animation(reduceMotion ? nil:.easeInOut(duration:0.24),value:poll.selectedOptions)
    }

    private func option(_ index:Int,closed:Bool)->some View{
        let enabled=canVote && !closed
        let selected=poll.selectedOptions.contains(index)
        let count=poll.voteCount(for:index)
        return Button{
            guard enabled,!poll.isClosed() else{return}
            withAnimation(reduceMotion ? nil:.easeInOut(duration:0.24)){onVote(index)}
        }label:{
            HStack(alignment:.top,spacing:7){
                ZStack{
                    Circle().strokeBorder(secondary,lineWidth:1.7)
                    Circle().fill(ink).opacity(selected ? 1:0)
                    Image(systemName:"checkmark")
                        .font(.system(size:12,weight:.semibold))
                        .foregroundStyle(fill).opacity(selected ? 1:0)
                }.frame(width:22,height:22)
                    .padding(.top,1).accessibilityHidden(true)
                VStack(alignment:.leading,spacing:5){
                    HStack(spacing:3){
                        Text(poll.options[index])
                            .font(.body).foregroundStyle(ink)
                            .fixedSize(horizontal:false,vertical:true)
                            .frame(maxWidth:.infinity,alignment:.leading)
                        if selected{
                            Avatar(initials:profileInitials,color:max(0,avatarIndex)%5,size:20,photoJPEG:profilePhoto)
                                .transition(.opacity)
                        }
                        Text("\(count)").font(.footnote.monospacedDigit())
                            .foregroundStyle(ink)
                            .frame(minWidth:8,alignment:.trailing)
                    }.frame(minHeight:22)
                    GeometryReader{geo in
                        ZStack(alignment:.leading){
                            Capsule().fill(ink.opacity(0.11))
                            Capsule().fill(ink)
                                .frame(width:selected ? geo.size.width:0)
                        }.clipped()
                    }.frame(height:8).accessibilityHidden(true)
                }
            }.padding(.vertical,9)
                .frame(maxWidth:.infinity,minHeight:55,alignment:.leading)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain).disabled(!enabled)
        .accessibilityLabel(poll.options[index])
        .accessibilityValue(count==1 ? "1 voto":"0 votos")
        .accessibilityAddTraits(selected ? .isSelected:[])
        .accessibilityHint(closed ? "Enquete encerrada":enabled ? (selected ? "Toque para retirar seu voto":"Toque para votar"):"Votação desativada")
    }
}

struct PixelPollVotesSheet:View {
    @EnvironmentObject private var model:PixelStore
    @Environment(\.dismiss) private var dismiss
    let conversationID:UUID
    let messageID:UUID
    let avatarIndex:Int
    private let cardColor=pixelAdaptiveColor(dark:0x202121,light:0xFFFFFF)
    private var poll:PixelPollMetadata?{
        model.chat(conversationID)?.messages.first(where:{$0.id==messageID && $0.kind=="poll"})?.pollMetadata
    }

    var body:some View{
        VStack(spacing:0){
            AccountHeader(title:"Votos na enquete",left:.close,leftLabel:"Fechar",action:{dismiss()}){EmptyView()}
                .padding(.top,12)
            ScrollView{
                VStack(alignment:.leading,spacing:35){
                    if let poll{
                        Text(poll.question).font(.headline)
                            .foregroundStyle(pixelInk)
                            .fixedSize(horizontal:false,vertical:true)
                            .padding(.horizontal,16).padding(.vertical,12)
                            .frame(maxWidth:.infinity,minHeight:48,alignment:.leading)
                            .background(cardColor,in:RoundedRectangle(cornerRadius:23))
                            .accessibilityAddTraits(.isHeader)
                        ForEach(poll.options.indices,id:\.self){index in
                            optionCard(poll,index:index)
                        }
                    }else{
                        Text("Enquete indisponível").font(.body).foregroundStyle(pixelMuted)
                            .frame(maxWidth:.infinity,minHeight:48)
                    }
                }
                .padding(.horizontal,16)
                .padding(.top,36)
                .padding(.bottom,24)
            }
        }
        .background(accountSheetBackground.ignoresSafeArea())
        .presentationDetents([.large])
        .presentationDragIndicator(.hidden)
        .presentationCornerRadius(40)
    }

    private func optionCard(_ poll:PixelPollMetadata,index:Int)->some View{
        let count=poll.voteCount(for:index)
        return VStack(spacing:0){
            HStack(alignment:.firstTextBaseline,spacing:6){
                Text(poll.options[index]).font(.title3.weight(.medium))
                    .foregroundStyle(pixelInk)
                    .fixedSize(horizontal:false,vertical:true)
                    .frame(maxWidth:.infinity,alignment:.leading)
                Text(count==1 ? "1 voto":"0 votos").font(.subheadline.weight(.medium))
                    .foregroundStyle(pixelMuted).fixedSize(horizontal:true,vertical:false)
                if poll.isLeading(index){
                    Image(systemName:"star.fill").font(.system(size:17))
                        .foregroundStyle(pixelMuted).accessibilityLabel("Opção mais votada")
                }
            }.padding(.horizontal,16).padding(.vertical,10)
                .frame(minHeight:48)
            if count>0{
                Rectangle().fill(pixelDivider).frame(height:1/UIScreen.main.scale).padding(.horizontal,19)
                HStack(spacing:7){
                    Avatar(initials:pixelProfileInitials(model.profile.name),color:max(0,avatarIndex)%5,size:36,photoJPEG:model.profile.photoJPEG)
                    Text("Você").font(.body).foregroundStyle(pixelInk)
                    Spacer(minLength:4)
                    if let date=poll.voteDate(for:index){
                        timestamp(date).font(.caption)
                    }else{
                        Text("Horário não registrado").font(.caption2).foregroundStyle(pixelMuted)
                            .multilineTextAlignment(.trailing)
                    }
                }.padding(.horizontal,18).padding(.vertical,6).frame(minHeight:48)
            }
        }.frame(maxWidth:.infinity)
            .background(cardColor,in:RoundedRectangle(cornerRadius:23))
    }

    private func timestamp(_ date:Date)->some View{
        let calendar=Calendar.current
        let formatter=DateFormatter()
        formatter.locale=Locale(identifier:"pt_BR")
        let day:String
        if calendar.isDateInToday(date){day="hoje"}
        else if calendar.isDateInYesterday(date){day="ontem"}
        else{formatter.dateFormat="d MMM";day=formatter.string(from:date)}
        formatter.dateFormat="HH:mm"
        let time=formatter.string(from:date)
        return HStack(spacing:4){
            Text(day).foregroundStyle(pixelMuted)
            Text(time).foregroundStyle(pixelInk)
        }.accessibilityElement(children:.combine)
    }
}
